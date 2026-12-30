function s = createStructOfTimeseries (varargin)
  % CREATESTRUCTOFTIMESERIES  Build a struct of timeseries-like structs from Name, Value pairs.
  if (mod (numel (varargin), 2) != 0)
    error ('ob_simulink:Usage', 'createStructOfTimeseries: supply Name, Value pairs');
  endif
  s = struct ();
  for k = 1:2:numel (varargin)
    s.(varargin{k}) = varargin{k+1};
  endfor
endfunction
