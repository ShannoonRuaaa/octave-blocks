function s = normalize_sdi_signal (name, val, block_path = '', port_idx = 1)
  % NORMALIZE_SDI_SIGNAL  Convert timeseries, SimulationData.Signal, or numeric data to SDI signal struct.
  units = '';
  if (isstruct (val) && isfield (val, 'Values'))
    if (isempty (name) && isfield (val, 'Name')), name = val.Name; endif
    if (isempty (block_path) && isfield (val, 'BlockPath'))
      if (isa (val.BlockPath, 'Simulink.SimulationData.BlockPath') && val.BlockPath.getLength () > 0)
        block_path = val.BlockPath.getBlock (1);
      elseif (ischar (val.BlockPath))
        block_path = val.BlockPath;
      endif
    endif
    if (isfield (val, 'PortIndex') && ! isempty (val.PortIndex)), port_idx = val.PortIndex; endif
    val = val.Values;
  endif
  if (isstruct (val) && isfield (val, 'Time') && isfield (val, 'Data'))
    ts = struct ('Time', double (val.Time(:)), 'Data', double (val.Data));
    if (isfield (val, 'Units')), units = val.Units; endif
  elseif (isnumeric (val))
    if (columns (val) >= 2 && rows (val) > 1)
      ts = struct ('Time', double (val(:, 1)), 'Data', double (val(:, 2:end)));
    else
      v = double (val(:));
      ts = struct ('Time', (0:numel (v) - 1)', 'Data', v);
    endif
  else
    error ('ob_simulink:InvalidParameter', 'Simulink.sdi: unsupported signal value type ''%s''', class (val));
  endif
  s = struct ('ID', 0, 'RunID', 0, 'Name', name, 'BlockPath', block_path, ...
              'PortIndex', port_idx, 'Values', ts, 'DataType', class (ts.Data), ...
              'Units', units, 'AbsTol', 0, 'RelTol', 0, 'TimeTol', 0);
endfunction
