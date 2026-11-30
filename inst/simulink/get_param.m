function varargout = get_param (varargin)
  % GET_PARAM  Read a model configuration or block parameter.
  %   value = get_param (OBJ, 'Param')
  %
  % Simulink-compatible wrapper around ob_simulink ('get_param', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  %
  % Inputs:
  %   OBJ     system name ('m'), block path ('m/G' or 'm/Sub/G'), or a
  %           cell array of paths (then value is a cell array).
  %   'Param' parameter name:
  %           - system: the configuration parameters StartTime, StopTime,
  %             Solver, FixedStep, RelTol, AbsTol, MaxStep, ZeroCrossControl,
  %             SaveFormat, ReturnWorkspaceOutputs and SimulationMode
  %             (case-insensitive), plus Name, FileName, Type, Dirty and
  %             ObjectParameters;
  %           - block: its dialog parameters (case-insensitive), plus
  %             BlockType, MaskType, Mask, Name, Parent, Type, Position,
  %             Ports and DialogParameters.
  %
  % Outputs:
  %   value   the value.  Configuration and dialog parameters are text;
  %           Dirty and Mask are 'on' or 'off'; Ports is Simulink's vector
  %           [in out enable trigger state lconn rconn ifaction reset event];
  %           Position is [left top right bottom]; ObjectParameters and
  %           DialogParameters are structs of current values.
  %
  % Errors: ob_simulink:NotFound and ob_simulink:UnknownParameter.
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Math Operations/Gain', 'm/G', 'Gain', '2.5');
  %   get_param ('m/G', 'Gain')                  % '2.5'
  %   get_param ('m/G', 'BlockType')             % 'Gain'
  %   get_param ('m/G', 'Ports')                 % [1 1 0 0 0 0 0 0 0 0]
  %   get_param ('m', 'StopTime')                % '10.0'
  %   bdclose ('m');
  %
  % See also: set_param, find_system, ob_simulink.
  varargout = cell (1, max (1, nargout));
  [varargout{:}] = ob_simulink ('get_param', varargin{:});
endfunction
