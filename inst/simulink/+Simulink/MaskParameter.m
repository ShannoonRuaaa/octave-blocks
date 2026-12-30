classdef MaskParameter < handle
  % MASKPARAMETER  Simulink.MaskParameter-compatible mask parameter handle.
  properties
    Name = ''
    Type = 'edit'
    Prompt = ''
    Value = ''
    Evaluate = 'on'
    Tunable = 'on'
    Enabled = 'on'
    Visible = 'on'
    Callback = ''
  endproperties

  methods
    function obj = MaskParameter (varargin)
      for k = 1:2:numel (varargin)
        if (k + 1 <= numel (varargin) && isprop (obj, varargin{k}))
          obj.(varargin{k}) = varargin{k+1};
        endif
      endfor
      if (isempty (obj.Prompt)), obj.Prompt = obj.Name; endif
    endfunction
  endmethods
endclassdef
