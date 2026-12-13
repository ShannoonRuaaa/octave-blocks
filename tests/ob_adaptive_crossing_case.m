function model = ob_adaptive_crossing_case ()
  % Both requested endpoints have a positive guard. The accepted samples
  % must expose the negative half-cycle between .25 and .75 seconds.
  model = ob_zero_crossing_example ();
  model.blocks(4).value = 0;
  model.blocks(7) = model.blocks(1);
  model.blocks(7).type = 'Gain'; model.blocks(7).value = 2*pi;
  model.blocks(8) = model.blocks(2);
  model.blocks(8).type = 'Function'; model.blocks(8).name = 'cos';
  model.edges(2,1) = 8;
  model.edges = [model.edges; 2 1 7 1; 7 1 8 1];
endfunction
