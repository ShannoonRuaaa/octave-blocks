function test_ob_editor_advanced ()
  test_path_cleanup = ob_test_setup ();
  % Drive block, library, port and external input editor callbacks with
  % scripted dialog answers.  Requires the Qt graphics toolkit.
  if (! any (strcmp (available_graphics_toolkits (), 'qt')))
    error ('test_ob_editor_advanced: run under the Octave GUI runtime with Qt available');
  endif
  graphics_toolkit ('qt');
  global OB_TEST_ANSWERS OB_TEST_ERRORS
  OB_TEST_ANSWERS = {}; OB_TEST_ERRORS = {};
  stubs = fullfile (tempname (), 'dialogs');
  mkdir (stubs);
  global OB_TEST_DEFAULTS
  OB_TEST_DEFAULTS = {};
  write_stub (stubs, 'inputdlg', ...
    {'function answer = inputdlg (varargin)', '  global OB_TEST_ANSWERS OB_TEST_DEFAULTS', ...
     '  if (isempty (OB_TEST_ANSWERS)), error (''unexpected dialog''); endif', ...
     '  if (numel (varargin) >= 4), OB_TEST_DEFAULTS = varargin{4}; endif', ...
     '  answer = OB_TEST_ANSWERS{1}; OB_TEST_ANSWERS(1) = [];', 'endfunction'});
  global OB_TEST_LIST
  OB_TEST_LIST = [];
  write_stub (stubs, 'listdlg', ...
    {'function [choice, ok] = listdlg (varargin)', '  global OB_TEST_LIST', ...
     '  if (isempty (OB_TEST_LIST)), error (''unexpected list dialog''); endif', ...
     '  choice = OB_TEST_LIST; ok = true; OB_TEST_LIST = [];', 'endfunction'});
  write_stub (stubs, 'errordlg', ...
    {'function h = errordlg (message, varargin)', '  global OB_TEST_ERRORS', ...
     '  OB_TEST_ERRORS{end+1} = message; h = [];', 'endfunction'});
  for chooser = {'uiputfile', 'uigetfile'}
    write_stub (stubs, chooser{1}, ...
      {sprintf('function [file, folder] = %s (varargin)', chooser{1}), ...
       '  file = ''editor-inputs.mat''; folder = fileparts (mfilename (''fullpath''));', 'endfunction'});
  endfor
  addpath (stubs); rehash ();
  previous = get (0, 'defaultfigurevisible'); set (0, 'defaultfigurevisible', 'off');
  fig = [];
  unwind_protect
    ob_simulink ('new_system', 'editor_open_test');
    unwind_protect
      ob_simulink ('add_block', 'simulink/Sources/Constant', 'editor_open_test/u');
      ob_simulink ('set_param', 'editor_open_test', 'StopTime', '2*pi', 'FixedStep', '1/7');
      fig = ob_simulink ('open_system', 'editor_open_test');
      assert (guidata (fig).config, [0 2*pi 1/7]);
      state = guidata (fig);
      assert (state.model.blocks(1).name, 'u');
      state.config = [0 pi 1/7];
      state.options.reltol = pi * 1e-6;
      state.options.abstol = pi * 1e-9;
      state.options.maxstep = pi / 100;
      state.options.accelerate = true;
      guidata (fig, state);
      OB_TEST_ANSWERS = {{}};
      press_button (fig, 'Settings');
      OB_TEST_ANSWERS = {OB_TEST_DEFAULTS};
      press_button (fig, 'Settings');
      assert (isempty (OB_TEST_ERRORS));
      assert (guidata (fig).config, state.config);
      assert (guidata (fig).options, state.options);
      delete (fig);
    unwind_protect_cleanup
      ob_simulink ('close_system', 'editor_open_test', 0);
    end_unwind_protect
    B = @(type, value, name) struct ('type', type, 'value', value, 'name', name, 'x', 0.2, 'y', 0.5);
    model.blocks = [B('Constant', 1, 'One') ...
                    B('Limited Integrator', struct ('initial', 0, 'lower', -1, 'upper', 1, 'reset', 'rising'), 'Limited') ...
                    B('Step', [1 -1 1], 'Reset') B('Scope', [], 'Scope')];
    model.edges = [1 1 2 1; 3 1 2 2; 2 1 4 1];
    fig = octave_blocks (model); drawnow ();

    % Add a Transport Delay with the compact numeric form.
    OB_TEST_ANSWERS = {{'0.5', '2'}};
    press_button (fig, 'Transport Delay');
    state = guidata (fig);
    assert (numel (state.model.blocks) == 5);
    assert (strcmp (state.model.blocks(5).type, 'Transport Delay'));
    assert (isequal (state.model.blocks(5).value, [0.5 2]));
    assert (state.selected == 5);
    assert (! isempty (strfind (get (state.status, 'string'), 'delay 0.5, initial 2')));

    % A matrix initial output is stored as a struct.
    OB_TEST_ANSWERS = {{'0.25', '[1 2]'}};
    press_button (fig, 'Transport Delay');
    state = guidata (fig);
    assert (isequal (state.model.blocks(6).value, struct ('delay', 0.25, 'initial', [1 2])));

    % Invalid parameters are reported and add nothing.
    OB_TEST_ANSWERS = {{'-1', '0'}};
    press_button (fig, 'Transport Delay');
    state = guidata (fig);
    assert (numel (state.model.blocks) == 6);
    assert (! isempty (strfind (OB_TEST_ERRORS{end}, 'positive')));

    % Add a Limited Integrator with a reset port.
    OB_TEST_ANSWERS = {{'0.5', '0', '2', 'either'}};
    press_button (fig, 'Limited Int.');
    state = guidata (fig);
    block = state.model.blocks(7);
    assert (strcmp (block.type, 'Limited Integrator'));
    assert (isequal (block.value, struct ('initial', 0.5, 'lower', 0, 'upper', 2, 'reset', 'either')));
    assert (ob_block_ports (block) == 2);
    assert (numel (state.graphics.blocks) == 7);

    % Editing the wired integrator to reset 'none' removes its reset wire,
    % and undo restores both the parameters and the wire.
    click_block (fig, 2);
    feval (get (fig, 'windowbuttonupfcn'), fig, []);
    OB_TEST_ANSWERS = {{'0', '-1', '1', 'none'}};
    press_button (fig, 'Edit');
    state = guidata (fig);
    assert (strcmp (state.model.blocks(2).value.reset, 'none'));
    edges = ob_edges (state.model);
    assert (! any (edges(:, 3) == 2 & edges(:, 4) == 2));
    assert (any (edges(:, 3) == 2 & edges(:, 4) == 1));
    press_button (fig, 'Undo');
    state = guidata (fig);
    assert (strcmp (state.model.blocks(2).value.reset, 'rising'));
    edges = ob_edges (state.model);
    assert (any (edges(:, 3) == 2 & edges(:, 4) == 2));

    % An invalid edit leaves the block unchanged.
    click_block (fig, 2);
    feval (get (fig, 'windowbuttonupfcn'), fig, []);
    OB_TEST_ANSWERS = {{'0', '1', '-1', 'rising'}};
    press_button (fig, 'Edit');
    state = guidata (fig);
    assert (state.model.blocks(2).value.upper == 1);
    assert (! isempty (strfind (OB_TEST_ERRORS{end}, 'lower <= upper')));
    assert (isempty (OB_TEST_ANSWERS));

    % The Subsystem dialog accepts 'compatibility' as the initial trigger
    % control, shows it again as text, and still parses numbers.
    delete (fig); fig = octave_blocks (ob_conditional_example ()); drawnow ();
    click_block (fig, 3);
    feval (get (fig, 'windowbuttonupfcn'), fig, []);
    OB_TEST_ANSWERS = {{'Conditional delay', 'rising', 'held', 'held', '{-1}', 'Compatibility', 'sampled'}};
    press_button (fig, 'Edit');
    state = guidata (fig);
    assert (strcmp (state.model.blocks(3).value.execution.initial_control, 'compatibility'));
    OB_TEST_ANSWERS = {{'Conditional delay', 'rising', 'held', 'held', '{-1}', '-1', 'sampled'}};
    press_button (fig, 'Edit');
    assert (strcmp (OB_TEST_DEFAULTS{6}, 'compatibility'));
    state = guidata (fig);
    assert (state.model.blocks(3).value.execution.initial_control == -1);
    assert (isempty (OB_TEST_ANSWERS));

    % Outputs while disabled takes one policy per Outport as a list, shows
    % it again as a list, and a single word still means every Outport.
    delete (fig); fig = octave_blocks (ob_enabled_multirate_example ()); drawnow ();
    click_block (fig, 3);
    feval (get (fig, 'windowbuttonupfcn'), fig, []);
    OB_TEST_ANSWERS = {{'Multirate enabled', 'enabled', 'held', 'held, reset', '{0, -4}', '0', 'sampled'}};
    press_button (fig, 'Edit');
    state = guidata (fig);
    assert (isequal (state.model.blocks(3).value.execution.outputs, {'held', 'reset'}));
    OB_TEST_ANSWERS = {{'Multirate enabled', 'enabled', 'held', 'reset', '{0, -4}', '0', 'sampled'}};
    press_button (fig, 'Edit');
    assert (strcmp (OB_TEST_DEFAULTS{4}, 'held, reset'));
    state = guidata (fig);
    assert (strcmp (state.model.blocks(3).value.execution.outputs, 'reset'));
    OB_TEST_ANSWERS = {{'Multirate enabled', 'enabled', 'held', 'held, reset, held', '{0, -4}', '0', 'sampled'}};
    press_button (fig, 'Edit');
    assert (! isempty (strfind (OB_TEST_ERRORS{end}, 'one held/reset per numbered Outport')));
    state = guidata (fig);
    assert (strcmp (state.model.blocks(3).value.execution.outputs, 'reset'));
    assert (isempty (OB_TEST_ANSWERS));

    % Adding and deleting an Outport inside a subsystem with a per-port
    % list keeps one policy per numbered Outport, so the model still runs.
    delete (fig); fig = octave_blocks (ob_gated_outputs_example ()); drawnow ();
    click_block (fig, 3);
    feval (get (fig, 'windowbuttonupfcn'), fig, []);
    press_button (fig, 'Enter');
    press_button (fig, 'Outport');
    state = guidata (fig);
    execution = state.model.blocks(3).value.execution;
    assert (isequal (execution.outputs, {'held', 'reset', 'held', 'held', 'held'}));
    assert (numel (execution.initial_outputs) == 5);
    ob_validate_model (state.model);
    click_block (fig, numel (state.model.blocks(3).value.blocks));
    feval (get (fig, 'windowbuttonupfcn'), fig, []);
    press_button (fig, 'Delete');
    state = guidata (fig);
    execution = state.model.blocks(3).value.execution;
    assert (isequal (execution.outputs, {'held', 'reset', 'held', 'held'}));
    assert (numel (execution.initial_outputs) == 4);
    ob_validate_model (state.model);

    % Library...: Transfer Fcn, PID Controller and Sum '+-', inserted with
    % their dialog parameters, equal the blocks add_block builds.
    press_button (fig, 'Up');
    paths = ob_simulink ('library_paths');
    shown = paths(cellfun (@isempty, regexp (paths, ...
      '^simulink/(Commonly Used Blocks|Ports & Subsystems)/|/From Workspace$', 'once')));
    cases = {'simulink/Continuous/Transfer Fcn', {'Numerator', '[2 1]', 'Denominator', '[1 3 2]'};
             'simulink/Discrete/Discrete FIR Filter', {'Coefficients', '[0.25 0.5 0.25]', 'SampleTime', '[0.5 0.125]'};
             'simulink/Continuous/PID Controller', {'P', '2', 'I', '0.5', 'D', '0.1', 'N', '50'};
             'simulink/Math Operations/Sum', {'Inputs', '+-'}};
    ob_simulink ('bdclose', 'all'); ob_simulink ('new_system', 'libref');
    errors = numel (OB_TEST_ERRORS);
    for k = 1:rows (cases)
      [unused, defaults] = ob_simulink ('library_block', cases{k, 1});
      fields = fieldnames (defaults); answer = struct2cell (defaults);
      for j = 1:2:numel (cases{k, 2})
        answer{strcmp (fields, cases{k, 2}{j})} = cases{k, 2}{j+1};
      endfor
      OB_TEST_LIST = find (strcmp (shown, cases{k, 1})); OB_TEST_ANSWERS = {answer};
      state = guidata (fig); count = numel (state.model.blocks);
      press_button (fig, 'Library...');
      state = guidata (fig);
      assert (numel (state.model.blocks) == count + 1, 'Library... added no block for %s', cases{k, 1});
      assert (state.selected == count + 1);
      block = state.model.blocks(end);
      ob_simulink ('add_block', cases{k, 1}, sprintf ('libref/B%d', k), cases{k, 2}{:});
      reference = ob_simulink ('get_model', 'libref');
      expected = reference.blocks(k);
      assert (strcmp (block.type, expected.type), '%s: type %s', cases{k, 1}, block.type);
      assert (isequal (block.value, expected.value), '%s: value differs from add_block', cases{k, 1});
      assert (isequal (block.simulink, expected.simulink), '%s: parameters differ from add_block', cases{k, 1});
    endfor
    assert (numel (OB_TEST_ERRORS) == errors, 'Library... reported: %s', strjoin (OB_TEST_ERRORS, '; '));
    ob_validate_model (state.model);
    ob_simulink ('bdclose', 'all');

    % Move an input, then delete the middle port. Parent wiring and shape
    % constraints must change together, including across Undo.
    delete (fig);
    child.blocks = [B('Inport', 1, 'a') B('Inport', 2, 'b') B('Inport', 3, 'c')];
    child.edges = zeros (0, 4);
    child.port_shapes = {[2 1], [3 1]};
    parent.blocks = [B('Constant', 1, 'u') B('Constant', [1;2], 'v') ...
                     B('Constant', [1;2;3], 'w') B('Subsystem', child, 'Sub')];
    parent.edges = [1 1 4 1; 2 1 4 2; 3 1 4 3];
    fig = octave_blocks (parent); drawnow ();
    click_block (fig, 4);
    feval (get (fig, 'windowbuttonupfcn'), fig, []);
    press_button (fig, 'Enter');
    click_block (fig, 3);
    feval (get (fig, 'windowbuttonupfcn'), fig, []);
    OB_TEST_ANSWERS = {{'1'}};
    press_button (fig, 'Edit');
    moved = guidata (fig).model;
    assert ([moved.blocks(4).value.blocks.value], [2 3 1]);
    assert (moved.blocks(4).value.port_shapes, {[], [2 1], [3 1]});
    click_block (fig, 1);
    feval (get (fig, 'windowbuttonupfcn'), fig, []);
    press_button (fig, 'Delete');
    changed = guidata (fig).model;
    assert (changed.edges, [1 1 4 1; 3 1 4 2]);
    assert (changed.blocks(4).value.port_shapes, {[], [3 1]});
    ob_validate_model (changed, true);
    press_button (fig, 'Undo');
    assert (guidata (fig).model, moved);

    % Inputs stages every port together. Rejecting the second port must
    % preserve both the data and the redo stack from the first edit.
    delete (fig);
    source = ob_input_example ();
    source.blocks(4) = B ('Inport', 2, 'Vector');
    source.port_shapes = {[1 1], [2 1]};
    source.inputs{2} = ob_input_signal (0, [1 2], [2 1]);
    fig = octave_blocks (source); drawnow ();
    original = guidata (fig);
    first = {'[0 1]', '[2; 4]', '[1 1]', 'linear', 'zero'};
    second = {'0', '[3 4]', '[2 1]', 'zoh', 'zero'};
    OB_TEST_ANSWERS = {first, second};
    press_button (fig, 'Inputs');
    edited = guidata (fig);
    assert (OB_TEST_DEFAULTS{5}, 'hold');
    assert (edited.model.inputs{1}.zero_after && edited.model.inputs{2}.zero_after);
    assert (edited.graphics.dirty && numel (edited.undo) == 1);
    press_button (fig, 'Undo');
    restored = guidata (fig);
    assert (restored.model, original.model);
    assert (! restored.graphics.dirty && numel (restored.redo) == 1);
    bad_shape = second; bad_shape{3} = '[1 2]';
    bad_policy = second; bad_policy{5} = 'repeat';
    for rejected = {{}, bad_shape, bad_policy}
      OB_TEST_ANSWERS = {first, rejected{1}};
      press_button (fig, 'Inputs');
      unchanged = guidata (fig);
      assert (unchanged.model, restored.model);
      assert (unchanged.undo, restored.undo);
      assert (unchanged.redo, restored.redo);
    endfor
    assert (! isempty (strfind (OB_TEST_ERRORS{end-1}, 'Inport 2 expects shape 2x1')));
    assert (! isempty (strfind (OB_TEST_ERRORS{end}, 'hold or zero')));
    press_button (fig, 'Redo');
    assert (guidata (fig).model, edited.model);
    press_button (fig, 'Save');
    assert (! guidata (fig).graphics.dirty);
    delete (fig);
    fig = octave_blocks (ob_input_example ()); drawnow ();
    press_button (fig, 'Load');
    loaded = guidata (fig).model;
    assert (loaded.inputs, edited.model.inputs);
    OB_TEST_ANSWERS = {{}};
    press_button (fig, 'Inputs');
    assert (OB_TEST_DEFAULTS{5}, 'zero');
    result = ob_run (loaded, [0 0.5 1 2]);
    assert (ob_scope_data(result, 3)', [0 1.25 3 3], 1e-10);
    first{4} = 'zoh'; first{5} = 'repeat 1';
    OB_TEST_ANSWERS = {first, second};
    press_button (fig, 'Inputs');
    OB_TEST_ANSWERS = {{}};
    press_button (fig, 'Inputs');
    assert (OB_TEST_DEFAULTS{5}, 'repeat 1');
    result = ob_run (guidata (fig).model, [0 1 4]);
    assert (ob_scope_data(result, 3)', [0 2 12], 1e-10);
  unwind_protect_cleanup
    if (! isempty (fig) && isgraphics (fig)), delete (fig); endif
    set (0, 'defaultfigurevisible', previous);
    rmpath (stubs); rehash ();
    confirm_recursive_rmdir (false, 'local');
    rmdir (fileparts (stubs), 's');
  end_unwind_protect
  disp ('Octave Blocks advanced editor tests passed');
endfunction

function write_stub (folder, name, lines)
  fid = fopen (fullfile (folder, [name '.m']), 'w');
  fprintf (fid, '%s\n', lines{:});
  fclose (fid);
endfunction

function click_block (fig, id)
  state = guidata (fig); body = state.graphics.bodies(id);
  feval (get (body, 'buttondownfcn'), body, []);
endfunction

function press_button (fig, label)
  button = findall (fig, 'style', 'pushbutton', 'string', label);
  assert (numel (button) == 1); feval (get (button, 'callback'), button, []);
endfunction
