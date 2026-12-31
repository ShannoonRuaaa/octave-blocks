classdef DiffRunResult
  % DIFFRUNRESULT  Result of comparing two SDI runs.
  properties
    BaselineRunID = 0
    CompareToRunID = 0
    Match = true
    Status = 'WithinTolerance'
    Results = {}
  endproperties

  methods
    function obj = DiffRunResult (r1, r2, results)
      if (nargin >= 3)
        obj.BaselineRunID = r1;
        obj.CompareToRunID = r2;
        obj.Results = results;
        all_ok = ! isempty (results);
        for k = 1:numel (results)
          if (! results{k}.Match), all_ok = false; break; endif
        endfor
        obj.Match = all_ok;
        if (all_ok)
          obj.Status = 'WithinTolerance';
        else
          obj.Status = 'OutOfTolerance';
        endif
      endif
    endfunction

    function n = Count (obj)
      n = numel (obj.Results);
    endfunction

    function r = getResultByIndex (obj, idx)
      r = obj.Results{idx};
    endfunction

    function r = getResultsByName (obj, name)
      r = {};
      for k = 1:numel (obj.Results)
        if (strcmp (obj.Results{k}.Name, name))
          r{end+1} = obj.Results{k};
        endif
      endfor
      if (numel (r) == 1), r = r{1}; endif
    endfunction
  endmethods

  methods (Static)
    function dr = getLatest ()
      dr = Simulink.sdi.sdi_store ('get_latest_diff');
    endfunction
  endmethods
endclassdef
