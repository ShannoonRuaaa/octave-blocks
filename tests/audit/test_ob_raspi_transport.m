function test_ob_raspi_transport ()
  % Run through raspi_loopback.py only, with an isolated local simulator.
  if (! strcmp (getenv ('OB_RASPI_LOOPBACK'),'1'))
    error ('Use the loopback test launcher.');
  endif
  if (! exist ('tcp','file')), pkg load instrument-control; endif
  if (isempty (getenv ('RASPI_INST')))
    pkg load raspi
  else
    addpath (getenv ('RASPI_INST'));
  endif
  board = raspi ('127.0.0.1','Timeout',3);
  m = ob_raspi_example ();
  opt = struct ('board',board);
  expect_error (@() ob_raspi_run (m,0,17,27,opt),'octave_blocks:RaspiWritesDisabled');
  opt.allow_writes = true;
  expect_error (@() ob_raspi_run (m,0,17,53,opt),'octave_blocks:RaspiPins');
  log = ob_raspi_run (m,0:.25:1,17,27,opt);
  assert (log.inputs,[0;1;1;0;0]);
  assert (log.outputs,[0;0;1;1;0]);
  assert (strcmp (log.mode,'live') && all (diff (log.elapsed)>0));
  expect_error (@() ob_raspi_run (m,0,17,27,opt),'octave_blocks:RaspiBit');
  try
    ob_raspi_run (m,0,17,22,opt);
    error ('Missing write failure');
  catch err
    assert (! isempty (strfind (err.message,'could not write pin 22')));
  end_try_catch
  m.blocks(3).type = 'Scope'; m.blocks(3).value = [];
  opt.allow_writes = false;
  log = ob_raspi_run (m,0,17,[],opt);
  assert (log.inputs,0);
  if (! isempty (getenv ('OB_GPIO_DIALOG')))
    check_editor (board);
  endif
  for pin = [17 22 27]
    assert (strcmp (configurePin (board,pin),'unset'));
  endfor
endfunction

function check_editor (board)
  graphics_toolkit ('qt');
  set (0,'defaultfigurevisible','off');
  assignin ('base','loopback_board',board);
  editor = octave_blocks ();
  cleanup = onCleanup (@() delete (editor));
  click (findall (editor,'label','Button to LED example (offline)'));
  click (findall (editor,'label','Map pins and run...'));
  panel = getappdata (editor,'ob_gpio_panel');
  widget = @(tag) findobj (panel,'tag',tag);
  set (widget ('inputs'),'string','17');
  set (widget ('outputs'),'string','27');
  set (widget ('board'),'string','loopback_board');
  addpath (getenv ('OB_GPIO_DIALOG'));
  setappdata (0,'test_gpio_answer','Cancel');
  click (widget ('live'));
  assert (get (widget ('status'),'string'),'Cancelled.');
  setappdata (0,'test_gpio_answer','Run live');
  click (widget ('live'));
  data = get (widget ('samples'),'data');
  assert (isequal (size (data),[5 4]),'%s',get (widget ('status'),'string'));
  assert (data(:,3),[0;0;1;1;0]);
  assert (all (diff (data(:,4))>0));
endfunction

function click (widget)
  feval (get (widget,'callback'),widget,[]);
endfunction

function expect_error (run,code)
  try
    run ();
  catch err
    assert (strcmp (err.identifier,code), '%s', err.message);
    return;
  end_try_catch
  error ('Missing expected error %s',code);
endfunction
