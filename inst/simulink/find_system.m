function varargout = find_system (varargin)
  % FIND_SYSTEM  Find loaded systems, or blocks by parameter value.
  %   paths = find_system ()
  %   paths = find_system (SYS)
  %   paths = find_system (SYS, 'Param', VALUE, ...)
  %   paths = find_system (SYS, 'SearchDepth', N, 'Param', VALUE, ...)
  %
  % Simulink-compatible wrapper around ob_simulink ('find_system', ...).
  % Enable the wrappers with ob_simulink_setup () after pkg load
  % octave-blocks, or with ob_setup ('simulink') in a source checkout.
  %
  % Inputs:
  %   SYS     system or subsystem to search.  With no input, find_system
  %           returns the names of all loaded systems.
  %   'Param', VALUE
  %           keep only objects whose get_param (path, 'Param') is the text
  %           VALUE exactly, e.g. 'BlockType', 'Gain'.  Objects without the
  %           parameter do not match.
  %   'SearchDepth', N
  %           number of levels below SYS to search (default: all).
  %           'FollowLinks', 'LookUnderMasks', 'MatchFilter', 'Variants' and
  %           'IncludeCommented' are accepted and ignored.
  %
  % Outputs:
  %   paths   column cell array of paths: SYS itself when it matches, then
  %           the matching blocks in creation order (Simulink sorts each
  %           diagram), with Enable, Trigger and Reset blocks last.
  %
  % Errors: ob_simulink:NotFound when SYS is not loaded.
  %
  % Example:
  %   new_system ('m');
  %   add_block ('simulink/Sources/Constant', 'm/C');
  %   add_block ('simulink/Math Operations/Gain', 'm/G');
  %   find_system ('m')                          % {'m'; 'm/C'; 'm/G'}
  %   find_system ('m', 'BlockType', 'Gain')     % {'m/G'}
  %   bdclose ('m');
  %
  % See also: get_param, bdIsLoaded.
  varargout = cell (1, max (1, nargout));
  [varargout{:}] = ob_simulink ('find_system', varargin{:});
endfunction
