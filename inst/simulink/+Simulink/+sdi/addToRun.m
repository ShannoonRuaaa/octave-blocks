function sig_ids = addToRun (run_id, mode, varargin)
  % ADDTORUN  Add signals from 'namevalue', 'vars', Dataset, or SimulationOutput to an SDI run.
  sig_ids = [];
  if (nargin < 2), return; endif
  if (strcmpi (mode, 'namevalue'))
    if (numel (varargin) < 2)
      error ('ob_simulink:Usage', 'Simulink.sdi.addToRun: ''namevalue'' requires names and values');
    endif
    names = varargin{1};
    vals = varargin{2};
    if (ischar (names)), names = {names}; vals = {vals}; endif
    for k = 1:numel (names)
      sig_ids = [sig_ids, append_item(run_id, names{k}, vals{k})];
    endfor
  elseif (strcmpi (mode, 'vars'))
    for k = 1:numel (varargin)
      item = varargin{k};
      if (ischar (item))
        val = evalin ('caller', item);
        sig_ids = [sig_ids, append_item(run_id, item, val)];
      else
        sig_ids = [sig_ids, append_item(run_id, sprintf ('Signal%d', k), item)];
      endif
    endfor
  else
    % Allow direct passing of Dataset or SimulationOutput without mode keyword
    sig_ids = append_item (run_id, '', mode);
  endif
endfunction

function ids = append_item (run_id, name, val)
  ids = [];
  if (isa (val, 'Simulink.SimulationData.Dataset'))
    for k = 1:val.numElements ()
      e = val.getElement (k);
      ename = '';
      if (isstruct (e) && isfield (e, 'Name') && ! isempty (e.Name)), ename = e.Name;
      elseif (! isempty (name)), ename = sprintf ('%s_%d', name, k);
      else ename = sprintf ('Element%d', k); endif
      s = Simulink.sdi.normalize_sdi_signal (ename, e);
      ids(end+1) = Simulink.sdi.sdi_store ('add_signal', run_id, s);
    endfor
  elseif (isstruct (val) && isfield (val, 'tout') && isfield (val, 'yout'))
    if (! isempty (val.yout))
      if (isstruct (val.yout) && isfield (val.yout, 'Elements'))
        for k = 1:numel (val.yout.Elements)
          e = val.yout.Elements(k);
          ename = e.Name;
          if (isempty (ename)), ename = sprintf ('yout_%d', k); endif
          s = Simulink.sdi.normalize_sdi_signal (ename, e);
          ids(end+1) = Simulink.sdi.sdi_store ('add_signal', run_id, s);
        endfor
      elseif (isnumeric (val.yout))
        for col = 1:columns (val.yout)
          ts = struct ('Time', val.tout(:), 'Data', val.yout(:, col));
          ename = 'yout';
          if (columns (val.yout) > 1), ename = sprintf ('yout_%d', col); endif
          s = Simulink.sdi.normalize_sdi_signal (ename, ts);
          ids(end+1) = Simulink.sdi.sdi_store ('add_signal', run_id, s);
        endfor
      endif
    endif
  else
    s = Simulink.sdi.normalize_sdi_signal (name, val);
    ids(end+1) = Simulink.sdi.sdi_store ('add_signal', run_id, s);
  endif
endfunction
