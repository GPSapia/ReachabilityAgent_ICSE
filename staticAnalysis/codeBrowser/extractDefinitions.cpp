#include "clang/AST/AST.h"
#include "clang/ASTMatchers/ASTMatchers.h"
#include "clang/ASTMatchers/ASTMatchFinder.h"
#include "clang/Frontend/FrontendActions.h"
#include "clang/Frontend/CompilerInstance.h"
#include "clang/Lex/PPCallbacks.h"
#include "clang/Lex/Preprocessor.h"
#include "clang/Tooling/Tooling.h"
#include "clang/Tooling/JSONCompilationDatabase.h"
#include "clang/Tooling/AllTUsExecution.h"
#include "llvm/Support/CommandLine.h"
#include "llvm/Support/raw_ostream.h"
#include <memory>

using namespace clang;
using namespace clang::tooling;
using namespace clang::ast_matchers;

// Callback to process each matched function definition
class FunctionPrinter : public MatchFinder::MatchCallback {
public:
    explicit FunctionPrinter(llvm::raw_ostream &OutStream) : Out(OutStream) {}

    void run(const MatchFinder::MatchResult &Result) override {
        const FunctionDecl *Func = Result.Nodes.getNodeAs<FunctionDecl>("func");
        if (Func && Func->hasBody()) {
            const SourceManager *SM = Result.SourceManager;
            SourceLocation Loc = Func->getLocation();

            if (SM->isWrittenInMainFile(Loc)) {
                FileID FID = SM->getFileID(Loc);
                const FileEntry *FE = SM->getFileEntryForID(FID);
                if (FE) {
                    std::string fullPath = FE->tryGetRealPathName().str();
                    unsigned Line = SM->getSpellingLineNumber(Loc);
                    Out << Func->getNameAsString() << " " << fullPath << ":" << Line << "\n";
                }
            }
        }
    }

private:
    llvm::raw_ostream &Out;
};

class StructPrinter : public MatchFinder::MatchCallback {
public:
    StructPrinter(llvm::raw_ostream &Out) : Out(Out) {}
    void run(const MatchFinder::MatchResult &Result) override {
        if (const auto *TD = Result.Nodes.getNodeAs<TypedefDecl>("typedefStruct"))
        {
            QualType QT = TD->getUnderlyingType();
            const auto *RT = QT->getAs<RecordType>();
            if (!RT) return;

            const RecordDecl *RD = RT->getDecl();
            if (!RD || !RD->isStruct() || !RD->isThisDeclarationADefinition()) return;

            const SourceManager *SM = Result.SourceManager;
            SourceLocation Loc = TD->getLocation();
            if (SM->isWrittenInMainFile(Loc)) {
                const FileEntry *FE = SM->getFileEntryForID(SM->getFileID(Loc));
                if (FE) {
                    llvm::SmallString<256> Path(FE->tryGetRealPathName());
                    llvm::sys::fs::make_absolute(Path);
                    llvm::sys::path::remove_dots(Path, true);

                    Out << TD->getNameAsString() << " "
                        << Path << ":" << SM->getSpellingLineNumber(Loc) << "\n";
                }
            }
        }

        else if (const auto *RD = Result.Nodes.getNodeAs<RecordDecl>("struct"))
        {
            std::string name = RD->getNameAsString();
            /*
                Avoid typdef we already processed
            */
            if (name != "")
            {
                if (RD->isStruct() && RD->isThisDeclarationADefinition())
                {
                    const SourceManager *SM = Result.SourceManager;
                    SourceLocation Loc = RD->getLocation();
                    if (SM->isWrittenInMainFile(Loc))
                    {
                        const FileEntry *FE = SM->getFileEntryForID(SM->getFileID(Loc));
                        if (FE) {
                            Out << name << " " << FE->tryGetRealPathName() << ":" << SM->getSpellingLineNumber(Loc) << "\n";
                        }
                    }
                }
            }
        }
    }
private:
    llvm::raw_ostream &Out;
};

class MacroPrinter : public clang::PPCallbacks {
public:
    explicit MacroPrinter(clang::SourceManager &SM, llvm::raw_ostream &Out) : SM(SM), Out(Out) {}

    void MacroDefined(const clang::Token &MacroNameTok, const clang::MacroDirective *MD) override {
        clang::SourceLocation Loc = MacroNameTok.getLocation();
        if (Loc.isInvalid() || SM.isInSystemHeader(Loc)) return;

        clang::PresumedLoc PLoc = SM.getPresumedLoc(Loc);
        if (!PLoc.isValid()) return;

        const FileEntry *FE = SM.getFileEntryForID(PLoc.getFileID());
        if (FE) {
            Out << MacroNameTok.getIdentifierInfo()->getName() << " " << FE->tryGetRealPathName() << ":" << PLoc.getLine() << "\n";
        }
    }

private:
    clang::SourceManager &SM;
    llvm::raw_ostream &Out;
};

class CombinedFrontendAction : public clang::ASTFrontendAction {
public:
    CombinedFrontendAction(MatchFinder *Finder,
                           FunctionPrinter *FuncPrinter,
                           StructPrinter *StructPrinterObj,
                           llvm::raw_ostream &MacroOut)
        : Finder(Finder), FuncPrinter(FuncPrinter), StructPrinterObj(StructPrinterObj), MacroOut(MacroOut) {}

    std::unique_ptr<clang::ASTConsumer> CreateASTConsumer(clang::CompilerInstance &CI,
                                                          llvm::StringRef InFile) override {
        // Inject preprocessor callbacks
        CI.getPreprocessor().addPPCallbacks(
            std::make_unique<MacroPrinter>(CI.getSourceManager(), MacroOut));

        return Finder->newASTConsumer();
    }

private:
    MatchFinder *Finder;
    FunctionPrinter *FuncPrinter;
    StructPrinter *StructPrinterObj;
    llvm::raw_ostream &MacroOut;
};

ArgumentsAdjuster getIncludeAdjuster() {
  return getInsertArgumentAdjuster("-I/opt/mosquitto/mosquitto-2.0.22/include", ArgumentInsertPosition::BEGIN);
}

class CombinedFrontendActionFactory : public clang::tooling::FrontendActionFactory {
public:
    CombinedFrontendActionFactory(clang::ast_matchers::MatchFinder *Finder,
                                  FunctionPrinter *FuncPrinter,
                                  StructPrinter *StructPrinterObj,
                                  llvm::raw_ostream &MacroOut)
        : Finder(Finder), FuncPrinter(FuncPrinter), StructPrinterObj(StructPrinterObj), MacroOut(MacroOut) {}

    std::unique_ptr<clang::FrontendAction> create() override {
        return std::make_unique<CombinedFrontendAction>(Finder, FuncPrinter, StructPrinterObj, MacroOut);
    }

private:
    clang::ast_matchers::MatchFinder *Finder;
    FunctionPrinter *FuncPrinter;
    StructPrinter *StructPrinterObj;
    llvm::raw_ostream &MacroOut;
};


// Main function
int main(int argc, const char **argv) {
    llvm::cl::OptionCategory ToolCategory("function-locator");
    llvm::cl::opt<std::string> BuildPath("p", llvm::cl::desc("Path to compile_commands.json"), llvm::cl::Required, llvm::cl::cat(ToolCategory));

    llvm::cl::ParseCommandLineOptions(argc, argv, "Function Locator Tool\n");

    std::string ErrorMessage;
    std::unique_ptr<CompilationDatabase> Compilations =
        JSONCompilationDatabase::loadFromDirectory(BuildPath, ErrorMessage);

    if (!Compilations) {
        llvm::errs() << "Failed to load compile_commands.json: " << ErrorMessage << "\n";
        return 1;
    }

    std::vector<std::string> SourceFiles = Compilations->getAllFiles();
    ClangTool Tool(*Compilations, SourceFiles);

    Tool.appendArgumentsAdjuster(getIncludeAdjuster());

    std::error_code EC;
    llvm::raw_fd_ostream Out("funcOut.txt", EC, llvm::sys::fs::OF_Text);
    llvm::raw_fd_ostream StructOut("structOut.txt", EC, llvm::sys::fs::OF_Text);
    llvm::raw_fd_ostream MacroOut("macroOut.txt", EC, llvm::sys::fs::OF_Text);

    if (EC) {
        llvm::errs() << "Error opening output file: " << EC.message() << "\n";
        return 1;
    }

    FunctionPrinter Printer(Out);
    StructPrinter StructPrinterObj(StructOut);
    MatchFinder Finder;

    /*
        Functions and structs
    */
    Finder.addMatcher(functionDecl(isDefinition()).bind("func"), &Printer);
    Finder.addMatcher(recordDecl(isStruct(), isDefinition()).bind("struct"), &StructPrinterObj);
    Finder.addMatcher(typedefDecl().bind("typedefStruct"), &StructPrinterObj);

    CombinedFrontendActionFactory Factory(&Finder, &Printer, &StructPrinterObj, MacroOut);

    return Tool.run(&Factory);
}