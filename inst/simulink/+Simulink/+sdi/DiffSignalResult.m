classdef DiffSignalResult
  % DIFFSIGNALRESULT  Result of comparing two SDI signals.
  properties
    BaselineSignalID = 0
    CompareToSignalID = 0
    Name = ''
    Match = false
    Status = 'OutOfTolerance'
    AbsTol = 0
    RelTol = 0
    TimeTol = 0
    MaxDifference = 0
    Diff = struct ('Time', [], 'Data', [])
  endproperties

  methods
    function obj = DiffSignalResult (s)
      if (nargin >= 1 && isstruct (s))
        f = fieldnames (s);
        for k = 1:numel (f)
          if (isprop (obj, f{k})), obj.(f{k}) = s.(f{k}); endif
        endfor
      endif
    endfunction
  endmethods
endclassdef
