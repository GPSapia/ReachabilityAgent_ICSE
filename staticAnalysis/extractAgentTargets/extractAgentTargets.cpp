#include "reachableComplIncludes.hpp"


using namespace clang;
using namespace clang::tooling;
using namespace clang::ast_matchers;

/*
    This prints all the functions defined in a given set of files.
    Specifically, I am using it for listing functions in a Linux kernel driver, after I capture the build commands for it.
*/

/*
    This is the list of all functions whose definition is in one of the file of the compilation database.
    This is needed later to build the call graph, where we discard all the externally defined functions.
*/
std::set<std::string> allProjectFunctions;

/*
    cyclomatic complexity map, here I don't distinguish by file:

        <functionName, cyclomaticComplexity>
*/
std::map<std::string, int> cyclomaticComplexityMap;

/*
    Every entry here is as follows:
    
        function_name ==> <functionsCalledFromIt>

*/
std::unordered_map<std::string, std::set<std::string>> calledFuncs_hashMap;


/*
    Every entry here is as follows:
            
        function_name ==> <len(reachableFuncs), reachableComplexity>
            
    where `reachableFuncs` are reachable either directly or indirectly (we don't keep cycles into account here)

    This is filled once we execute the DFS algorithm that computes the reachable complexity for every function.

    This is the central data structure of this approach.
*/
std::map<std::string, std::pair<int, int>> reachableFuncs_hashMap;


/*
    The discovered potential entry points will go here
*/
std::vector<std::string> discovered_API;

/*
    Source files of the current driver
*/
std::vector<std::string> sources;

static llvm::cl::opt<bool> keepExternalFunctions("extFunc",
    llvm::cl::desc("Specify if you want to consider also external functions in the analysis"),
    llvm::cl::init(false));

static llvm::cl::opt<bool> excludeMain("excludeMain",
    llvm::cl::desc("Exclude from targets the functions that are reachable with a stack trace with main function in it"),
    llvm::cl::init(false));
    
static llvm::cl::opt<bool> excludeEntryPoints("excludeEntryPoints",
    llvm::cl::desc("Exclude from targets the functions that are likely entry points"),
    llvm::cl::init(false));

// Visitor to analyze functions
class CyclomaticComplexityAnalyzer : public RecursiveASTVisitor<CyclomaticComplexityAnalyzer>
{
    public:
        explicit CyclomaticComplexityAnalyzer(ASTContext &Context, std::string inputFile, SourceManager &SM) :
            Context(Context), inputFile(inputFile), SM(SM) {}
        
        /*
            This computes cyclomatic complexity and fills the map that associates to each function its cyclomatic complexity
        */
        bool VisitFunctionDecl(FunctionDecl *FD)
        {
            /*
                Is the currently visited function one that we want to analyze?
                This checks whether both of the following are true:

                    1) We are processing a function definition and not just a declaration (i.e. we need to handle the body)
                    2) The function we are visiting is defined in one of the source file of the target program. This check is needed because this method is called also for function of external libraries (I think...)
            */
            if (!isInterestingFunction(FD))
            {
                return true;
            }

            /*
                Needed later to prune the various data structures before running the actual analysis
            */
            std::string FuncName = FD->getQualifiedNameAsString();
            allProjectFunctions.insert(FuncName);

            /*
                Get the name of the function whose definition you're visiting and save it
            */
            std::string functionName = FD->getNameAsString();
            currentlyVisitedFunctionDeclaration = functionName;

            /*
                So that calls made inside this function will be visited.
                This is necessary because `VisitCallExpr` will be called in any case (I think...)
            */
            visitCalls = true;

            /*
                Build the control flow graph (CFG) of the function you're visiting
                This is needed to compute its cyclomatic complexity
            */
            Stmt *Body = FD->getBody();
            std::unique_ptr<CFG> cfg = CFG::buildCFG(FD, Body, &Context, CFG::BuildOptions());

            if (!cfg)
            {
                llvm::outs() << "  [Error] Failed to generate CFG.\n";
                return true;
            }

            // Compute cyclomatic complexity
            int numEdges = 0, numNodes = 0;
            for (const auto *block : *cfg)
            {
                numNodes++;
                numEdges += block->succ_size(); // Count outgoing edges
            }

            int complexity = numEdges - numNodes + 2; // P = 1 (single function)

            cyclomaticComplexityMap[functionName] = complexity;

            return true;
        }

        /*
            This is called after the above (once for each call that the currently visited function does)
            This fill the map that associates to each function the functions it calls
        */
        bool VisitCallExpr(CallExpr *Call) 
        {

            if (!visitCalls)
                return true;
            
            /*
                Get the callee of this function call
            */
            FunctionDecl *Callee = Call->getDirectCallee();
            StringRef FileName;

            if (!Callee)
                return true;

            /*
                for every function, save the functions it calls
                later, we will delete from this all externally defined functions. An alternative would be to directly insert here only the internally defined functions, but
                this wuold require an additional run over the program, which would be less efficient.
            */
            calledFuncs_hashMap[currentlyVisitedFunctionDeclaration].insert(Callee->getNameAsString());


            return true;
        }

    private:

        /*
            Helper methods
        */
        bool isInterestingFunction(FunctionDecl *FD)
        {
            /*
                Make sure that we are visiting a function definition (so that we can explore its body)
            */
            if (!FD->hasBody())
                return false;

            /*
               Make sure that this function is defined in the code of the target project.
               First, retrieve here the location of its definition
            */
            SourceLocation Loc = FD->getLocation();
            if (!Loc.isValid())
                return false;
            
            /*
                Retrieve the file where the function definition is located
            */
            StringRef FileName = SM.getFilename(Loc);

            /*
                Since we go here for every file in the project, this check is sufficient to make sure that we visit all the only the functions
                declared in the project.
            */
            if (FileName.str() != inputFile)
            {
                return false;
            }

            return true;
        }

        ASTContext &Context;
        std::string inputFile;
        std::string currentlyVisitedFunctionDeclaration;
        bool visitCalls = false;
        SourceManager &SM;
};

// AST Consumer to use with LibTooling
class CyclomaticComplexityConsumer : public ASTConsumer
{
    public:
        explicit CyclomaticComplexityConsumer(ASTContext &Context, std::string inputFile, SourceManager &SM)
            : cyclomaticComplexityVisitor(Context, inputFile, SM), inFile(inputFile) {}

        void HandleTranslationUnit(ASTContext &Context) override
        {
            cyclomaticComplexityVisitor.TraverseDecl(Context.getTranslationUnitDecl());
        }

    private:
        CyclomaticComplexityAnalyzer cyclomaticComplexityVisitor;
        std::string inFile;
};

class CyclomaticComplexityAction : public ASTFrontendAction 
{
public:
    std::unique_ptr<ASTConsumer> CreateASTConsumer(CompilerInstance &CI, StringRef inputFile) override
    {
        SourceManager &SM = CI.getSourceManager();
        std::string inFile = inputFile.str();
        return std::make_unique<CyclomaticComplexityConsumer>(CI.getASTContext(), inFile, SM);
    }
};


std::pair<int, int> computeReachableComplexity(std::string functionName, std::unordered_set<std::string> &visited)
{

    /*
        If you already visited this function, you don't need to add its complexity (i.e. you already added it before)
    */
    if (visited.count(functionName) > 0)
    {
        return {0,0};
    }

    // Mark the function as visited
    visited.insert(functionName);
            
    // Start with the current function: it can reach itself
    int reachableFuncs = 1;
    // for sure every function can reach its own complexity
    int reachableComplexity = cyclomaticComplexityMap[functionName];
    int len_calledFunctions = 0;

    /*
        Functions called by this function. This vector was filled earlier
    */
    std::set<std::string> calledFunctions = calledFuncs_hashMap[functionName];
            
    // Iterate over all functions that the current function calls
    for (const auto &f : calledFunctions) 
    {
        // Keep track only of the ones that were not visited so far (this avoid cycles)
        if (!visited.count(f)) 
        {
            len_calledFunctions++;
        }
    }

    // Base Case: No new functions called; in this case, the complexity you can reach is just your own
    if (len_calledFunctions == 0)
    {
        return {reachableFuncs, reachableComplexity};
    }

    // Recursive Step: Explore each called function
    for (const auto &f : calledFunctions) 
    {
        if (!visited.count(f)) 
        {

            auto [nrReachableFuncs, complexity] = computeReachableComplexity(f, visited);          
                    
            reachableFuncs += nrReachableFuncs;
            reachableComplexity += complexity;
        }
    }

    return {reachableFuncs, reachableComplexity};
}

void extractAPI(std::vector<std::pair<std::string, std::pair<int, int>>> sortedVector)
{
    std::vector<std::string> calledFuncTmp;

    for (const auto &entry : sortedVector)
    {   
        /*
            We only care about functions with a non-zero reachable complexity
        */
        if (entry.second.second == 0)
        {
            continue;
        }
        /*
            Retrieve the functions called by the current func we are exploring;
            these cannot be API (this does not consider the case where a function is both an API and used internally;
            intuitively, I think this case is more frequent in parser handling recursions (e.g. XML) than other kind of software,
            like networking libraries)
        */
        std::set<std::string> calledFuncs = calledFuncs_hashMap[entry.first];

        for (const auto &f : calledFuncs)
        {
            calledFuncTmp.push_back(f);
        }

        if (std::find(calledFuncTmp.begin(), calledFuncTmp.end(), entry.first) == calledFuncTmp.end())
        {
            discovered_API.push_back(entry.first);
        }
    }

    llvm::outs() << "Extracted API: " << "\n";

    for (const auto &f : discovered_API)
    {
       llvm::outs() << f << "\n";
    }
}

/*
    Find a stack trace from one of the potential entry points to the target function
*/
bool computeStackTrace(const std::string& currentFunction, const std::string& targetFunction, std::unordered_set<std::string>& visited, std::vector<std::string>& path)
{
    path.push_back(currentFunction);

    if (currentFunction == targetFunction)
        return true;
    
    if (visited.count(currentFunction))
    {
        path.pop_back();
        return false; // Avoid cycles
    }

    visited.insert(currentFunction);

    auto it = calledFuncs_hashMap.find(currentFunction);

    if (it != calledFuncs_hashMap.end())
    {
        for (const auto& calledFunc : it->second)
        {
            if (computeStackTrace(calledFunc, targetFunction, visited, path))
            {
                return true;
            }
        }
    }
    
    path.pop_back();
    return false;
}

/*
    See whether a function is reachable from one of the extracted entry points
    If yes, print the stack trace
*/
bool printStackTraces(const std::string& targetFunction)
{
    std::unordered_set<std::string> visited;
    std::vector<std::string> trace;

    int numTraces = 0;

    bool retVal = false;
    
    for (const auto& entry : discovered_API)
    {
        visited.clear(); // Reset for each entry point
        trace.clear();
        if (computeStackTrace(entry, targetFunction, visited, trace))
        {
            bool printTrace = true;
            /*
                Check if `main()` is in the stacktrace
            */
            if (excludeMain && std::find(trace.begin(), trace.end(), "main") != trace.end())
            {
                llvm::outs() << "excluding main()\n";
                printTrace = false;
            }
            
            if (excludeEntryPoints && trace.size() <= 1)
            {
                llvm::outs() << "excluding entry points\n";
                printTrace = false;
                return false;           // if the current target function is an entry point, let's skip it
            }

            /*
                Let's limit the analysis only on targets that are reachable by stacktraces that are no longer than 10 functions (and keep the expenses low)

            */
            if (trace.size() > 10)
            {
                printTrace = false;
            }

            if (printTrace)
            {
                numTraces++;
                retVal = true;
                for (auto func : trace)
                {
                    llvm::outs() << func << ": " << cyclomaticComplexityMap[func] << "\n";
                }
                llvm::outs() << "\n";
            }
            
            /*
                To limit the info we give to the agent
            */
            if (numTraces == 5)
            {
                break;
            }
        }
    }

    return retVal;
}

/*
    Keep only internally defined functions (i.e. functions that are not defined in external libraries)
    This can be disabled with a command line switch
*/
void filterCalledFunctions()
{
    for (auto &[caller, calledFunctions] : calledFuncs_hashMap) {
        for (auto it = calledFunctions.begin(); it != calledFunctions.end(); )
        {
            if (allProjectFunctions.find(*it) == allProjectFunctions.end())
            {
                it = calledFunctions.erase(it); // Erase and move iterator forward
            }
            else
            {
                ++it;
            }
        }
    }
}

int main(int argc, const char **argv) 
{
    llvm::cl::OptionCategory ExtractAgentTargetCategory("extractAgentTargets options");

    llvm::cl::opt<std::string> OptCompileCommands(
        "p", llvm::cl::desc("Specify path to compile_commands.json"),
        llvm::cl::Required, llvm::cl::cat(ExtractAgentTargetCategory));
    
    llvm::cl::opt<int> numTargets(
        "numTargets", llvm::cl::desc("Specify the number of targets you want to extract"),
        llvm::cl::Required, llvm::cl::cat(ExtractAgentTargetCategory));
    

    llvm::cl::ParseCommandLineOptions(argc, argv);

    // Load compile_commands.json manually
    std::string ErrorMessage;
    auto CompilationDatabase = JSONCompilationDatabase::loadFromFile(
        OptCompileCommands, ErrorMessage, 
        clang::tooling::JSONCommandLineSyntax::AutoDetect);

    if (!CompilationDatabase) 
    {
        llvm::errs() << "Error loading compile_commands.json: " << ErrorMessage << "\n";
        return 1;
    }

    // Extract source files from the loaded database
    for (const auto &command : CompilationDatabase->getAllCompileCommands()) 
    {
        /*
            Not sure why we get sigbus inside LLVM, to avoid it we need to exclude these files
        */
        if (command.Filename.find("/opt/proftpd/proftpd/utils/scoreboard.c") == std::string::npos &&
            command.Filename.find("/opt/bind/bind9/lib/dns/result.c") == std::string::npos &&
            command.Filename.find("/opt/bind/bind9/lib/ns/client.c") == std::string::npos &&
            command.Filename.find("/opt/bind/bind9/lib/ns/update.c") == std::string::npos &&
            command.Filename.find("tests") == std::string::npos &&
            command.Filename.find("/opt/bind/bind9/bin/named/log.c") == std::string::npos)
        	sources.push_back(command.Filename);
        else
           llvm::outs() << "not inserting " << command.Filename << "\n";
    }

    llvm::outs() << sources.size() << "\n";

    // Initialize Clang Tool
    ClangTool Tool(*CompilationDatabase, sources);

    /*
        bind9 include paths and flags
    */
    Tool.appendArgumentsAdjuster(clang::tooling::getInsertArgumentAdjuster(
    "-I/opt/bind/bind9/lib/isc/include", clang::tooling::ArgumentInsertPosition::BEGIN));
    Tool.appendArgumentsAdjuster(clang::tooling::getInsertArgumentAdjuster(
    "-I/opt/bind/bind9/bin/named/include/", clang::tooling::ArgumentInsertPosition::BEGIN));
    Tool.appendArgumentsAdjuster(
    clang::tooling::getInsertArgumentAdjuster(
        "-Wno-null-character", 
        clang::tooling::ArgumentInsertPosition::END));
     Tool.appendArgumentsAdjuster(
     clang::tooling::getInsertArgumentAdjuster(
        "-Wno-implicit-function-declaration", 
        clang::tooling::ArgumentInsertPosition::END));

    /*
        Fill the data structured needed to implement the various processing on the call graph
    */
    Tool.run(newFrontendActionFactory<CyclomaticComplexityAction>().get());

    /*
        Decide whether to keep external functions in the analysis
    */
    if (keepExternalFunctions.getNumOccurrences() == 0)
    {
        llvm::outs() << "Filtering external functions calls\n";
        filterCalledFunctions();   
    }
    
    // Convert map to a vector of pairs for sorting by value
    std::vector<std::pair<std::string, int>> sortedVec(cyclomaticComplexityMap.begin(), cyclomaticComplexityMap.end());

    // Sort vector by value (ascending order)
    std::sort(sortedVec.begin(), sortedVec.end(),
        [](const std::pair<std::string, int>& a, const std::pair<std::string, int>& b) {
            return a.second > b.second; // Sort by value
        });
    
    /*
        Now we have everything to compute the raechable complexity and extract driver API
    */

    for (const auto &pair : cyclomaticComplexityMap)
    {
        std::unordered_set<std::string> visited;
        auto [numReachableFuncs, complexity] = computeReachableComplexity(pair.first, visited);

        reachableFuncs_hashMap[pair.first] = std::make_pair(numReachableFuncs, complexity);
    }

    /*
        Now the reachable complexity hash map is filled
    */

    /*
        Print functions sorted by reachable complexity
    */
    std::vector<std::pair<std::string, std::pair<int, int>>> sortedVector(reachableFuncs_hashMap.begin(), reachableFuncs_hashMap.end());

    std::sort(sortedVector.begin(), sortedVector.end(),
    [](const auto &a, const auto &b)
    {
        return a.second.second > b.second.second;  // Compare by complexity
    });

    /*
        Now we have functions sorted by complexity. Finally, let's extract API
    */

    extractAPI(sortedVector);

    llvm::outs() << "\nStack traces to targets: " << "\n\n";

    int i = 0;
    for (const auto& [key, value] : sortedVec)
    {
        if (i == numTargets)
            break;
 
        if (printStackTraces(key))
        {
            i++;
            llvm::outs() << "\n==================\n";
        }
    }
}
