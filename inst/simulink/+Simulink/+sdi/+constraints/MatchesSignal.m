classdef MatchesSignal
  % MATCHESSIGNAL  Test constraint verifying that an actual signal matches a baseline within tolerances.
  properties
    Baseline = []
    AbsTol = 0
    RelTol = 0
    TimeTol = 0
  endproperties

  methods
    function obj = MatchesSignal (baseline, varargin)
      obj.Baseline = baseline;
      if (numel (varargin) == 1 && isstruct (varargin{1}))
        o = varargin{1};
        if (isfield (o, 'AbsTol')), obj.AbsTol = o.AbsTol; endif
        if (isfield (o, 'RelTol')), obj.RelTol = o.RelTol; endif
        if (isfield (o, 'TimeTol')), obj.TimeTol = o.TimeTol; endif
      else
        for k = 1:2:numel (varargin)
          if (k + 1 > numel (varargin)), break; endif
          switch lower (varargin{k})
            case {'abstol', 'withabstol'}, obj.AbsTol = varargin{k+1};
            case {'reltol', 'withreltol'}, obj.RelTol = varargin{k+1};
            case {'timetol', 'withtimetol'}, obj.TimeTol = varargin{k+1};
          endswitch
        endfor
      endif
    endfunction

    function [tf, max_diff] = satisfiedBy (obj, actual)
      [t1, y1] = extract_ty (obj.Baseline);
      [t2, y2] = extract_ty (actual);
      if (isequal (t1, t2))
        a1 = y1; a2 = y2;
      else
        t = unique ([t1; t2]);
        t = t(t >= max (t1(1), t2(1)) & t <= min (t1(end), t2(end)));
        a1 = interp1 (t1, y1, t, 'linear');
        a2 = interp1 (t2, y2, t, 'linear');
      endif
      err = abs (a2 - a1);
      tol = obj.AbsTol + obj.RelTol * abs (a1);
      max_diff = max (err(:));
      if (isempty (max_diff)), max_diff = 0; endif
      tf = all (err(:) <= tol(:));
    endfunction
  endmethods
endclassdef

function [t, y] = extract_ty (x)
  if (isa (x, 'Simulink.sdi.Signal'))
    t = x.Values.Time(:); y = x.Values.Data;
  elseif (isstruct (x) && isfield (x, 'Values'))
    t = x.Values.Time(:); y = x.Values.Data;
  elseif (isstruct (x) && isfield (x, 'Time') && isfield (x, 'Data'))
    t = x.Time(:); y = x.Data;
  else
    y = double (x(:));
    t = (0:numel (y) - 1)';
  endif
endfunction
