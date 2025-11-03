# Variables
LLVM_INCLUDE := $(shell llvm-config-18 --includedir)
LLVM_FLAGS := $(shell llvm-config-18 --cxxflags --ldflags --libs core)
CLANG_LIBS := -lclangTooling -lclangFrontend -lclangDriver -lclangSerialization \
             -lclangParse -lclangSema -lclangAST -lclangAPINotes  -lclangBasic -lclangSupport -lclangAnalysis \
             -lclangEdit -lclangLex -lclangASTMatchers \
						 -lclangRewrite

CXXFLAGS := --std=c++17 -pthread

extractAgentTargets: extractAgentTargets.cpp $(OBJ_FILES)
	@clang++ $^ -o $@ -I$(LLVM_INCLUDE) $(LLVM_FLAGS) $(CLANG_LIBS) $(CXXFLAGS) 2>&1