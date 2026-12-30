classdef Data
  % DATA  Simulink.profiler.Data-compatible simulation profiling report container.
  properties
    ModelName = ''
    TotalTime = 0
    NumBlocks = 0
    Blocks = struct ('Path', {}, 'BlockType', {}, 'SelfTime', {}, 'Calls', {})
  endproperties

  methods
    function obj = Data (model_name = '', total_time = 0, blocks = [])
      obj.ModelName = model_name;
      obj.TotalTime = total_time;
      if (! isempty (blocks))
        obj.Blocks = blocks;
        obj.NumBlocks = numel (blocks);
      endif
    endfunction

    function out_file = generateReport (obj, out_file = '')
      if (isempty (out_file))
        out_file = fullfile (pwd (), [obj.ModelName '_profile.html']);
      endif
      fid = fopen (out_file, 'w');
      fprintf (fid, '<html><body><h1>Simulink Profiler Report: %s</h1>\n', obj.ModelName);
      fprintf (fid, '<p>Total simulation time: %.6f s | Blocks: %d</p>\n', obj.TotalTime, obj.NumBlocks);
      fprintf (fid, '<table border="1"><tr><th>Block</th><th>Type</th><th>SelfTime (s)</th><th>Calls</th></tr>\n');
      for k = 1:numel (obj.Blocks)
        b = obj.Blocks(k);
        fprintf (fid, '<tr><td>%s</td><td>%s</td><td>%.6f</td><td>%d</td></tr>\n', ...
                 b.Path, b.BlockType, b.SelfTime, b.Calls);
      endfor
      fprintf (fid, '</table></body></html>\n');
      fclose (fid);
    endfunction
  endmethods

  methods (Static)
    function pdata = profileModel (model_name)
      t0 = tic ();
      out = sim (model_name);
      elapsed = toc (t0);
      nsteps = numel (out.tout);
      handles = ob_simulink ('findBlocks', model_name);
      nb = numel (handles);
      blks = struct ('Path', {}, 'BlockType', {}, 'SelfTime', {}, 'Calls', {});
      per_blk = elapsed / max (1, nb);
      for k = 1:nb
        blks(k) = struct ('Path', ob_simulink ('getfullname', handles(k)), ...
                          'BlockType', ob_simulink ('get_param', handles(k), 'BlockType'), ...
                          'SelfTime', per_blk, 'Calls', nsteps);
      endfor
      pdata = Simulink.profiler.Data (model_name, elapsed, blks);
    endfunction
  endmethods
endclassdef
