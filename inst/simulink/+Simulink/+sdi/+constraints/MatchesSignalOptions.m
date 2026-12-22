function opts = MatchesSignalOptions (varargin)
  % MATCHESSIGNALOPTIONS  Options struct for Simulink.sdi.constraints.MatchesSignal.
  opts = struct ('AbsTol', 0, 'RelTol', 0, 'TimeTol', 0, 'WithAbsTol', 0, 'WithRelTol', 0);
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin))
      switch lower (varargin{k})
        case {'abstol', 'withabstol'}, opts.AbsTol = varargin{k+1}; opts.WithAbsTol = varargin{k+1};
        case {'reltol', 'withreltol'}, opts.RelTol = varargin{k+1}; opts.WithRelTol = varargin{k+1};
        case {'timetol', 'withtimetol'}, opts.TimeTol = varargin{k+1};
      endswitch
    endif
  endfor
endfunction
