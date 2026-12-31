function varargout = dict_registry (action, varargin)
  % DICT_REGISTRY  Session registry for open Simulink.data.Dictionary handles.
  key = '__octave_blocks_sldd__';
  if (isappdata (0, key)), reg = getappdata (0, key);
  else reg = struct ('paths', {{}}, 'dicts', {{}}); endif
  switch action
    case 'get'
      p = canonicalize_path (varargin{1});
      pos = find (strcmp (reg.paths, p), 1);
      if (isempty (pos)), varargout{1} = [];
      else varargout{1} = reg.dicts{pos}; endif
    case 'put'
      p = canonicalize_path (varargin{1});
      d = varargin{2};
      pos = find (strcmp (reg.paths, p), 1);
      if (isempty (pos))
        reg.paths{end+1} = p;
        reg.dicts{end+1} = d;
      else
        reg.dicts{pos} = d;
      endif
      setappdata (0, key, reg);
    case 'remove'
      p = canonicalize_path (varargin{1});
      pos = find (strcmp (reg.paths, p), 1);
      if (! isempty (pos))
        reg.paths(pos) = [];
        reg.dicts(pos) = [];
        setappdata (0, key, reg);
      endif
    case 'all'
      varargout{1} = reg.dicts;
    case 'clear'
      setappdata (0, key, struct ('paths', {{}}, 'dicts', {{}}));
  endswitch
endfunction

function p = canonicalize_path (f)
  [d, n, e] = fileparts (f);
  if (isempty (e)), e = '.sldd'; endif
  if (isempty (d)), d = pwd (); endif
  p = fullfile (d, [n e]);
endfunction
