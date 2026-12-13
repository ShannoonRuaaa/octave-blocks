function cases = ob_reset_combined_cases ()
  % Simulink R2026b, reference_ob_reset_enabled('-1','Combined')'.
  % Each model shares its data and controls across three reset times.
  traces = [
    -9 -5 -5 11 11 11 11 13 13
    -9 -5 -5 11 11 11 11 13 13
    -9 -5 -5 11 11 11 11 13 13
    -9 -5 -9 11 -9 -9 -9 13 13
    -9 -5 -5 11 -9 -9 -9 13 13
    -9 -5 -5 11 -9 -9 -9 13 13
    -9 -5 -5 -5 -5 -5 -5 -5 -5
    -9 -5 -5 -5 -5 -5 -5 -5 -5
    -9 -5 -5 11 11 11 11 -5 -5
    -9 -5 -9 -5 -9 -9 -9 -5 -5
    -9 -5 -5 -5 -9 -9 -9 -5 -5
    -9 -5 -5 11 -9 -9 -9 -5 -5
    -9 -9 -5 -5 -5 -5 12 12 16
    -9 -9 -5 -5 -5 -5 12 12 16
    -9 -9 -5 -5 -5 -5 12 12 16
    -9 -9 -5 -5 -9 -9 12 12 16
    -9 -9 -5 -9 -9 -9 12 12 16
    -9 -9 -5 -5 -9 -9 12 12 16
    -9 -9 -5 -5 -5 -5 -5 -5 16
    -9 -9 -5 -5 -5 -5 -5 -5 16
    -9 -9 -5 -5 -5 -5 -5 -5 16
    -9 -9 -5 -5 -9 -9 -5 -5 16
    -9 -9 -5 -9 -9 -9 -5 -5 16
    -9 -9 -5 -5 -9 -9 -5 -5 16
    -9 -5 11 12 12 12 13 16 17
    -9 -5 11 12 12 12 13 16 17
    -9 -5 11 12 12 12 13 16 17
    -9 -5 11 12 -9 -9 13 16 17
    -9 -5 11 12 -9 -9 13 16 17
    -9 -5 11 12 -9 -9 13 16 17
    -9 -5 -5 12 12 12 -5 16 17
    -9 -5 11 -5 -5 -5 -5 16 17
    -9 -5 11 12 12 12 -5 16 17
    -9 -5 -5 12 -9 -9 -5 16 17
    -9 -5 11 -5 -9 -9 -5 16 17
    -9 -5 11 12 -9 -9 -5 16 17];
  outer = rmfield (ob_combined_control_example (), 'inputs');
  outer.execution = struct ('mode', 'reset_rising');
  outer.blocks(1).type = 'Inport';
  for id = 1:3, outer.blocks(id).value = id; endfor
  outer.blocks(4).value.blocks(2).value = -5;
  outer.blocks(5).type = 'Outport'; outer.blocks(5).value = 1;
  model.blocks = outer.blocks(1:3);
  model.inputs = {ob_input_signal(0:8,(10:18)'), ob_input_signal([0 4 6],[1;0;1]), ...
                  ob_input_signal(0:8,[-1;1;-1;1;-1;1;-1;1;-1])};
  model.edges = zeros (0, 4);
  for at = [2 3 5]
    id = numel (model.blocks) + 1;
    model.blocks(id:id+2) = outer.blocks([1 4 5]);
    model.blocks(id).type = 'Step'; model.blocks(id).value = [at 0 1];
    model.blocks(id+2).type = 'Scope'; model.blocks(id+2).value = [];
    model.edges = [model.edges; 1 1 id+1 1; 2 1 id+1 2; 3 1 id+1 3; id 1 id+1 4; id+1 1 id+2 1];
  endfor
  cases = struct ('name',{},'model',{},'expected',{},'scopes',{});
  k = 0;
  for mode = {'enabled_rising','enabled_falling','enabled_either'}
    for states = {'held','reset'}
      for outputs = {'held','reset'}
        outer.blocks(4).value.execution = struct ('mode',mode{1},'states',states{1}, ...
                                                  'outputs',outputs{1},'initial_outputs',{{-9}});
        for id = [5 8 11], model.blocks(id).value = outer; endfor
        name = sprintf ('reset_%s_%s_%s', mode{1}, states{1}, outputs{1});
        cases(end+1) = struct ('name',name,'model',model,'expected',traces(k+(1:3),:)', ...
                               'scopes',[6 9 12]);
        k += 3;
      endfor
    endfor
  endfor
endfunction
