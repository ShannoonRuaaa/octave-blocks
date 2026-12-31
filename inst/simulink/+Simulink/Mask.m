classdef Mask < handle
  % MASK  Simulink.Mask-compatible programmatic block mask handle.
  properties
    BlockPath = ''
    Type = ''
    Description = ''
    Help = ''
    Display = ''
    Initialization = ''
    Parameters = {}
  endproperties

  methods
    function obj = Mask (block_path = '')
      obj.BlockPath = block_path;
    endfunction

    function p = addParameter (obj, varargin)
      p = Simulink.MaskParameter (varargin{:});
      for k = 1:numel (obj.Parameters)
        if (strcmp (obj.Parameters{k}.Name, p.Name))
          error ('ob_simulink:NameInUse', 'Simulink.Mask.addParameter: parameter ''%s'' already exists', p.Name);
        endif
      endfor
      obj.Parameters{end+1} = p;
    endfunction

    function p = getParameter (obj, name)
      for k = 1:numel (obj.Parameters)
        if (strcmp (obj.Parameters{k}.Name, name))
          p = obj.Parameters{k};
          return;
        endif
      endfor
      p = [];
    endfunction

    function removeParameter (obj, name)
      for k = 1:numel (obj.Parameters)
        if (strcmp (obj.Parameters{k}.Name, name))
          obj.Parameters(k) = [];
          return;
        endif
      endfor
    endfunction

    function ws = getWorkspaceVariables (obj)
      ws = struct ('Name', {}, 'Value', {});
      for k = 1:numel (obj.Parameters)
        p = obj.Parameters{k};
        val = p.Value;
        if (strcmpi (p.Evaluate, 'on') && ischar (val) && ! isempty (val))
          try
            val = evalin ('base', val);
          catch
          end_try_catch
        endif
        ws(end+1) = struct ('Name', p.Name, 'Value', val);
      endfor
    endfunction

    function delete (obj)
      key = '__octave_blocks_masks__';
      if (isappdata (0, key))
        reg = getappdata (0, key);
        pos = find (strcmp (reg.paths, obj.BlockPath), 1);
        if (! isempty (pos))
          reg.paths(pos) = [];
          reg.masks(pos) = [];
          setappdata (0, key, reg);
        endif
      endif
    endfunction
  endmethods

  methods (Static)
    function m = create (block_arg)
      bpath = ob_simulink ('getfullname', block_arg);
      key = '__octave_blocks_masks__';
      if (isappdata (0, key)), reg = getappdata (0, key);
      else reg = struct ('paths', {{}}, 'masks', {{}}); endif
      pos = find (strcmp (reg.paths, bpath), 1);
      if (! isempty (pos))
        error ('ob_simulink:NameInUse', 'Simulink.Mask.create: block ''%s'' is already masked', bpath);
      endif
      m = Simulink.Mask (bpath);
      reg.paths{end+1} = bpath;
      reg.masks{end+1} = m;
      setappdata (0, key, reg);
    endfunction

    function m = get (block_arg)
      bpath = ob_simulink ('getfullname', block_arg);
      key = '__octave_blocks_masks__';
      m = [];
      if (isappdata (0, key))
        reg = getappdata (0, key);
        pos = find (strcmp (reg.paths, bpath), 1);
        if (! isempty (pos)), m = reg.masks{pos}; endif
      endif
    endfunction
  endmethods
endclassdef
