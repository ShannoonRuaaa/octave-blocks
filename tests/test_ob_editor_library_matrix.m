function test_ob_editor_library_matrix ()
  % Drive the Qt editor for every visible Library entry, in both profiles.
  % Only the modal dialogs are scripted. Run in a fresh Octave process.
  cleanup = ob_test_setup ();
  assert (any (strcmp (available_graphics_toolkits (), 'qt')), 'Qt is required');
  graphics_toolkit ('qt');
  global OB_UI_PICK OB_UI_PATHS OB_UI_ANSWER OB_UI_ERRORS
  global OB_UI_DISCARD
  OB_UI_DISCARD = 'Cancel';
  OB_UI_PICK = ''; OB_UI_PATHS = {}; OB_UI_ANSWER = 'defaults'; OB_UI_ERRORS = {};
  folder = tempname ();
  mkdir (folder);
  original = path ();
  visible = get (0, 'defaultfigurevisible');
  profile = ob_simulink ('compatibility');
  fig = [];
  prior_figures = findall (0, 'type', 'figure');
  had_result = evalin ('base', 'exist ("ob_last_result", "var")');
  if (had_result), old_result = evalin ('base', 'ob_last_result'); endif
  unwind_protect
    stub (folder, 'questdlg', {
      'function choice = questdlg (varargin)'
      'global OB_UI_DISCARD'
      'choice = OB_UI_DISCARD;'
      'endfunction'});
    stub (folder, 'listdlg', {
      'function [idx,ok] = listdlg (varargin)'
      'global OB_UI_PICK OB_UI_PATHS'
      'OB_UI_PATHS = varargin{2};'
      'idx = find (strcmp (OB_UI_PATHS, OB_UI_PICK)); ok = isscalar (idx);'
      'endfunction'});
    stub (folder, 'inputdlg', {
      'function answer = inputdlg (varargin)'
      'global OB_UI_ANSWER'
      'answer = varargin{4};'
      'if (strcmp (OB_UI_ANSWER, "cancel")), answer = {}; endif'
      'if (strcmp (OB_UI_ANSWER, "invalid")), answer{1} = "1+"; endif'
      'endfunction'});
    stub (folder, 'errordlg', {
      'function h = errordlg (msg, varargin)'
      'global OB_UI_ERRORS'
      'OB_UI_ERRORS{end+1} = msg; h = [];'
      'endfunction'});
    addpath (folder, '-begin');
    set (0, 'defaultfigurevisible', 'off');
    ob_simulink ('compatibility', 'native');
    fig = octave_blocks (ob_example ());
    check_toolbar (fig);
    delete (fig); fig = [];
    for mode = {'native', 'R2026b'}
      ob_simulink ('compatibility', mode{1});
      fig = octave_blocks (ob_example ());
      OB_UI_PICK = '';
      initial = guidata (fig);
      press (fig, 'Library...');
      unchanged (fig, initial);
      paths = OB_UI_PATHS;
      expected = ob_simulink ('library_paths');
      hidden = regexp (expected, '^simulink/(Commonly Used Blocks|Ports & Subsystems)/|/From Workspace$', 'once');
      assert (isequal (sort (paths(:)), sort (expected(cellfun (@isempty, hidden))(:))));
      assert (! isempty (paths) && numel (unique (paths)) == numel (paths));
      OB_UI_PICK = 'simulink/Math Operations/Gain';
      OB_UI_ANSWER = 'cancel';
      press (fig, 'Library...');
      unchanged (fig, initial);
      OB_UI_ANSWER = 'invalid';
      press (fig, 'Library...');
      unchanged (fig, initial);
      assert (numel (OB_UI_ERRORS) == 1);
      OB_UI_ERRORS = {}; OB_UI_ANSWER = 'defaults';
      count = 0;
      for k = 1:numel (paths)
        OB_UI_PICK = paths{k};
        try
          before = guidata (fig);
          press (fig, 'Library...');
          assert (isempty (OB_UI_ERRORS), strjoin (OB_UI_ERRORS, ' / '));
          added = guidata (fig);
          id = numel (before.model.blocks) + 1;
          assert (numel (added.model.blocks) == id && added.selected == id);
          item = added.model.blocks(id);
          port = find (strcmp (paths{k}, {'simulink/Sources/In1', 'simulink/Sinks/Out1'}));
          if (! isempty (port))
            kinds = {'Inport', 'Outport'};
            assert (strcmp (item.type, kinds{port}) && item.value == 1);
            rate = [0 0];
          else
            [block, params, rate] = ob_simulink ('library_block', paths{k}, item.name);
            assert (strcmp (item.type, block.type) && isequaln (item.value, block.value));
            assert (isequaln (item.simulink.Params, params));
          endif
          assert (sum (strcmp ({added.model.blocks.name}, item.name)) == 1);
          actual = [0 0];
          if (isfield (added.model,'sample_times')), actual = added.model.sample_times(id,:); endif
          assert (actual, rate);
          % Select a different block first. Clicking an already selected
          % block cannot detect a broken label, port or background handler.
          for part = reshape (added.graphics.blocks{id}, 1, [])
            click (fig, added.graphics.bodies(1), 1);
            click (fig, part, id);
            count += 1;
          endfor
          assert (isequaln (guidata (fig).model, added.model));
          press (fig, 'Delete');
          assert (numel (guidata (fig).model.blocks) == id-1);
          press (fig, 'Undo');
          assert (isequaln (guidata (fig).model, added.model));
          press (fig, 'Redo');
          assert (numel (guidata (fig).model.blocks) == id-1);
          press (fig, 'Undo'); press (fig, 'Undo');
          assert (isequaln (guidata (fig).model, before.model));
          assert (isempty (OB_UI_ERRORS), strjoin (OB_UI_ERRORS, ' / '));
        catch err
          error ('Editor %s, %s, line %d: %s', mode{1}, paths{k}, err.stack(1).line, err.message);
        end_try_catch
        if (mod (k, 10) == 0), printf ('%s: %d/%d library entries\n', mode{1}, k, numel (paths)); fflush (stdout); endif
      endfor
      printf ('PASS %s: %d library entries, %d clickable parts\n', mode{1}, numel (paths), count);
      delete (fig); fig = [];
    endfor
  unwind_protect_cleanup
    if (! isempty (fig) && isgraphics (fig)), delete (fig); endif
    delete (setdiff (findall (0, 'type', 'figure'), prior_figures));
    if (had_result), assignin ('base', 'ob_last_result', old_result);
    else evalin ('base', 'clear ob_last_result'); endif
    set (0, 'defaultfigurevisible', visible);
    path (original);
    ob_simulink ('compatibility', profile);
    clear global OB_UI_PICK OB_UI_PATHS OB_UI_ANSWER OB_UI_ERRORS OB_UI_DISCARD
    for name = {'listdlg', 'inputdlg', 'errordlg', 'questdlg'}
      file = fullfile (folder, [name{1} '.m']);
      if (exist (file,'file')), unlink (file); endif
    endfor
    rmdir (folder);
  end_unwind_protect
endfunction

function check_toolbar (fig)
  global OB_UI_DISCARD OB_UI_ERRORS
  press (fig, 'New');
  empty = guidata (fig);
  assert (isempty (empty.model.blocks));
  press (fig, 'Run');
  assert (numel (OB_UI_ERRORS) == 1 && ! isempty (strfind (OB_UI_ERRORS{1}, 'Scope')));
  OB_UI_ERRORS = {};
  controls = {'Constant','Time','Step','Gain','Sum','Product','Delay','Integrator', ...
              'Discrete Int.','Function','Scope','Subsystem','Inport','Outport', ...
              'Rate Transition','Saturation','Dead Zone','Switch','Transport Delay','Limited Int.'};
  for label = controls
    press (fig, label{1});
    state = guidata (fig);
    assert (isempty (OB_UI_ERRORS) && numel (state.model.blocks) == 1, label{1});
    click (fig, state.graphics.bodies(1), 1);
    press (fig, 'Undo');
    assert (isequaln (guidata (fig).model, empty.model), label{1});
  endfor
  % A complete circuit made exclusively with toolbar and canvas callbacks.
  for label = {'Constant','Gain','Scope'}, press (fig, label{1}); endfor
  dirty = guidata (fig);
  press (fig, 'New'); unchanged (fig, dirty);
  feval (get (fig, 'closerequestfcn'), fig, []);
  assert (isgraphics (fig)); unchanged (fig, dirty);
  for id = 1:2
    press (fig, 'Connect');
    for target = id:id+1
      h = guidata (fig).graphics.bodies(target);
      feval (get (h, 'buttondownfcn'), h, []);
    endfor
    assert (rows (guidata (fig).model.edges) == id);
  endfor
  check_run (fig, true);
  press (fig, 'Disconnect');
  for id = 2:3
    h = guidata (fig).graphics.bodies(id);
    feval (get (h, 'buttondownfcn'), h, []);
  endfor
  assert (rows (guidata (fig).model.edges) == 1);
  press (fig, 'Undo'); check_run (fig, true);
  OB_UI_DISCARD = 'Discard';
  for label = {'Oscillator', 'Nested Demo', 'Input Demo', 'Rate Demo', 'Control Demo'}
    press (fig, label{1});
    check_run (fig, false);
  endfor
  assert (isempty (OB_UI_ERRORS), strjoin (OB_UI_ERRORS, ' / '));
  printf ('PASS toolbar: %d palette controls, circuit, dirty-state cancellation and five demos\n', numel (controls));
endfunction

function check_run (fig, constant)
  global OB_UI_ERRORS
  existing = findall (0, 'type', 'figure');
  assignin ('base', 'ob_last_result', []);
  before = guidata (fig);
  press (fig, 'Run');
  assert (isempty (OB_UI_ERRORS), strjoin (OB_UI_ERRORS, ' / '));
  created = setdiff (findall (0, 'type', 'figure'), existing);
  result = evalin ('base', 'ob_last_result');
  assert (! isempty (created) && isstruct (result) && all (diff (result.t) > 0));
  assert (result.t([1 end])(:)', before.config(1:2), 1e-12);
  if (constant), assert (all (ob_scope_data (result, 3) == 1)); endif
  assert (isequaln (guidata (fig).model, before.model));
  delete (created);
endfunction

function stub (folder, name, lines)
  fid = fopen (fullfile (folder, [name '.m']), 'wt');
  assert (fid >= 0);
  close_file = onCleanup (@() fclose (fid));
  fprintf (fid, '%s\n', lines{:});
endfunction

function unchanged (fig, before)
  state = guidata (fig);
  assert (isequaln (state.model, before.model) && isequaln (state.undo, before.undo));
  assert (isequaln (state.redo, before.redo) && state.selected == before.selected);
endfunction

function press (fig, label)
  button = findall (fig, 'style', 'pushbutton', 'string', label);
  assert (isscalar (button) && strcmp (get (button, 'enable'), 'on'), label);
  feval (get (button, 'callback'), button, []);
  drawnow ();
endfunction

function click (fig, part, id)
  assert (isgraphics (part) && strcmp (get (part,'hittest'), 'on'));
  assert (strcmp (get (part,'pickableparts'), 'all') && getappdata (part,'ob_block_id') == id);
  feval (get (part,'buttondownfcn'), part, []);
  state = guidata (fig);
  assert (state.selected == id && state.dragging);
  assert (get (state.graphics.bodies(id), 'facecolor'), [1 .83 .5]);
  feval (get (fig,'windowbuttonupfcn'), fig, []);
  assert (! guidata (fig).dragging);
endfunction
