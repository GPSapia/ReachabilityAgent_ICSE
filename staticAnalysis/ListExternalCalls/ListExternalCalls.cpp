#include "includes.hpp"

using namespace clang;
using namespace clang::ast_matchers;
using namespace clang::tooling;

/*
    source files of the project
*/
std::vector<std::string> sources;
std::vector<std::string> foundCalls;    // avoid duplicates

std::ofstream outFile("output.txt");

/*
    We are not interested in calls to these libraries
*/
std::vector<std::string> notInterestingLibraries = {"glib", "stdio.h", "time.h", "unistd.h", "string.h", "strings.h", "malloc.h", "/sys/", "errno.h", "stdlib.h", "signal.h", "pwd.h", "grp.h", "dlfcn.h", "/bits/", "dirent.h", "ctype.h"};

// Optional list of strings
static llvm::cl::list<std::string> targetLibraries(
    "targetLibraries",
    llvm::cl::desc("Specify target libraries (optional)"),
    llvm::cl::CommaSeparated
);

static llvm::cl::list<std::string> librariesToSkip(
    "librariesToSkip",
    llvm::cl::desc("Specify libraries to skip (optional)"),
    llvm::cl::CommaSeparated
);

static llvm::cl::opt<bool> skipAllExternal("skipAllExternal",
    llvm::cl::desc("don't print all calls to external libraries; false by default"),
    llvm::cl::init(false));

class FunctionCallHandler : public MatchFinder::MatchCallback
{
    public:
        explicit FunctionCallHandler(std::set<std::string>& libraryFunctions)
            : libraryFunctions(libraryFunctions) {}
        
        /*
            Simple heuristics that indicate whether some function is worth fuzzing
        */
        bool isInterestingFunction(const FunctionDecl *FuncDecl, std::string funcName)
        {
            std::string returnType = FuncDecl->getReturnType().getAsString();
            std::string functionSignature = returnType + " " + funcName + "(";

            bool isInteresting = false;

            for (unsigned i = 0; i < FuncDecl->getNumParams(); i++)
            {
                const ParmVarDecl* Param = FuncDecl->getParamDecl(i);
                const QualType ParamType = Param->getType();
                std::string paramName = Param->getNameAsString();

                functionSignature += ParamType.getAsString() + " " + paramName;
                if (i < FuncDecl->getNumParams() - 1)
                {
                    functionSignature += ", ";
                }

                // Check if the parameter is a char*
                if (ParamType->isPointerType() &&
                    ParamType->getPointeeType().isCanonical() &&
                    (ParamType->getPointeeType().getAsString() == "char" ||
                     ParamType->getPointeeType().getAsString() == "const char")) {

                    outFile << "Function '" << funcName
                                 << "' has at least one (char*) argument!\n";
                    isInteresting = true;
                }
            }

            functionSignature += ")";
            
            if (isInteresting)
                outFile << functionSignature << "\n\n";

            return isInteresting;
        }

        void run(const MatchFinder::MatchResult& Result) override
        {
            if (const CallExpr* Call = Result.Nodes.getNodeAs<CallExpr>("funcCall"))
            {
                if (const FunctionDecl* FuncDecl = Call->getDirectCallee())
                {
                    std::string funcName = FuncDecl->getNameAsString();
                    /*
                        Avoid processing duplicates
                    */
                    if (std::find(foundCalls.begin(), foundCalls.end(), funcName) != foundCalls.end())
                    {
                        return;
                    }

                    // Get function declaration source location
                    SourceManager& SM = Result.Context->getSourceManager();
                    SourceLocation Loc = FuncDecl->getLocation();

                    std::string headerFile = SM.getFilename(Loc).str();

                    /*
                        If you want to find calls to functions defined by specific external libraries
                    */
                    if (!targetLibraries.empty())
                    {
                        std::any_of(targetLibraries.begin(), targetLibraries.end(), [&](const std::string& b)
                        {
                            if (headerFile.find(b) != std::string::npos)
                            {
                                foundCalls.push_back(funcName);
                                outFile << "Function Call: " << funcName << " (Defined in: " << headerFile << ")\n";
                                return true;
                            }
                            return false;
                        });

                        return;
                    }
                    
                    /*
                        We don't care about system libraries, we are targeting only program specific ones
                    */
                    if (!skipAllExternal && SM.isInSystemHeader(Loc)) 
                    {
                        if (!librariesToSkip.empty())
                        {
                            // consider also the optional command line argument `librariesToSkip` in the libraries that are not interesting
                            notInterestingLibraries.insert(notInterestingLibraries.end(), librariesToSkip.begin(), librariesToSkip.end());
                        }

                        bool skipLib = std::any_of(notInterestingLibraries.begin(), notInterestingLibraries.end(), [&](const std::string& b)
                        {
                            return headerFile.find(b) != std::string::npos || headerFile.empty();
                        });

                        if (!skipLib)
                        {
                            if (!headerFile.empty())
                            {
                                outFile << "Function Call: " << funcName << " (Defined in: " << headerFile << ")\n";
                            }
                            else
                            {
                                outFile << "Function Call: " << funcName << " (Unknown Location)\n";
                            }
                            
                            /*
                                See whether this function is worth fuzzing (very simple for now)
                            */
                            isInterestingFunction(FuncDecl, funcName);
                        }
                    }
                }
            }
        }

    private:
        std::set<std::string>& libraryFunctions;
};

class FunctionCallFinderAction : public ASTFrontendAction
{
    public:
        std::unique_ptr<ASTConsumer> CreateASTConsumer(CompilerInstance& CI, llvm::StringRef) override
        {
            Finder.addMatcher(callExpr().bind("funcCall"), &Handler);
            return Finder.newASTConsumer();
        }

    private:
        std::set<std::string> libraryFunctions;
        FunctionCallHandler Handler = FunctionCallHandler(libraryFunctions);
        MatchFinder Finder;
};

static llvm::cl::OptionCategory MyToolCategory("Function Call Analyzer Options");

int main(int argc, const char** argv)
{

    /*
        Load compilation database
    */
    llvm::cl::opt<std::string> OptCompileCommands(
        "p", llvm::cl::desc("Specify path to compile_commands.json"),
        llvm::cl::Required, llvm::cl::cat(MyToolCategory));
    
    llvm::cl::ParseCommandLineOptions(argc, argv);

    std::string ErrorMessage;
    auto CompilationDatabase = JSONCompilationDatabase::loadFromFile(
        OptCompileCommands, ErrorMessage, 
        clang::tooling::JSONCommandLineSyntax::AutoDetect);
    
    if (!CompilationDatabase) 
    {
        llvm::errs() << "Error loading compile_commands.json: " << ErrorMessage << "\n";
        return 1;
    }

    /*
        Extract sources from compilation database
    */
    for (const auto &command : CompilationDatabase->getAllCompileCommands()) 
    {
        
        sources.push_back(command.Filename);
    }

    /*
        Look for external functions
    */
    ClangTool Tool(*CompilationDatabase, sources);
    return Tool.run(newFrontendActionFactory<FunctionCallFinderAction>().get());
}