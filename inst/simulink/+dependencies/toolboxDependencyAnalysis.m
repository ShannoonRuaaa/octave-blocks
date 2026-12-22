function pList = toolboxDependencyAnalysis (files)
  % TOOLBOXDEPENDENCYANALYSIS  Return product/toolbox dependencies for the specified files.
  [~, pList] = dependencies.fileDependencyAnalysis (files);
endfunction
