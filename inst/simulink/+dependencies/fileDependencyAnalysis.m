function [fList, pList] = fileDependencyAnalysis (files)
  % FILEDEPENDENCYANALYSIS  Scan MATLAB/Octave files for local file dependencies.
  if (ischar (files)), files = {files}; endif
  fList = {};
  queue = files(:)';
  while (! isempty (queue))
    cur = queue{1}; queue(1) = [];
    w = which (cur);
    if (isempty (w) && exist (cur, 'file')), w = cur; endif
    if (isempty (w) || any (strcmp (fList, w))), continue; endif
    fList{end+1} = w;
    if (exist (w, 'file') && ! isempty (regexp (w, '\.m$', 'once')))
      txt = fileread (w);
      tokens = unique (regexp (txt, '\b([A-Za-z]\w*)\s*\(', 'tokens'));
      cur_dir = fileparts (w);
      for k = 1:numel (tokens)
        cand = fullfile (cur_dir, [tokens{k}{1} '.m']);
        if (exist (cand, 'file') && ! any (strcmp (fList, cand)))
          queue{end+1} = cand;
        endif
      endfor
    endif
  endwhile
  pList = struct ('Name', {'GNU Octave', 'Octave Blocks'}, 'Version', {OCTAVE_VERSION, '1.2.5'});
endfunction
