function model = ob_raspi_example ()
  % Return a digital input -> unit delay -> digital output GPIO diagram.
  %   model = ob_raspi_example ()
  % Edit with octave_blocks (model), or simulate the included button trace:
  %   log = ob_raspi_run (model, 0:.25:1, 17, 27);
  % Normal editor Run and this default example never access hardware.
  model = ob_example ();
  model.blocks(1).type = 'Inport'; model.blocks(1).value = 1;
  model.blocks(1).name = 'Digital input (button)';
  model.blocks(2).type = 'Unit Delay'; model.blocks(2).value = 0;
  model.blocks(2).name = 'One sample delay';
  model.blocks(3).type = 'Outport'; model.blocks(3).value = 1;
  model.blocks(3).name = 'Digital output (LED)';
  model.blocks(4) = model.blocks(3); model.blocks(4).type = 'Scope';
  model.blocks(4).name = 'LED trace'; model.blocks(4).value = [];
  model.blocks(4).y = .25; model.edges(end+1,:) = [2 4];
  model.sample_times = [0 0; .25 0; 0 0; 0 0];
  model.inputs = {ob_input_signal([0; .25; .75], [0; 1; 0])};
endfunction
