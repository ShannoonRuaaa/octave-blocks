function test_ob_raspi_run ()
  % No raspi installation/physical board is required or contacted.
  cleanup = ob_test_setup ();
  m = ob_raspi_example (); t = 0:.25:1;
  log = ob_raspi_run (m, t, 17, 27);
  assert (strcmp (log.mode, 'mock') && isempty (log.elapsed));
  assert (log.inputs, [0;1;1;0;0]); assert (log.outputs, [0;0;1;1;0]);
  r = ob_run (m, t); assert (log.outputs, ob_scope_data (r, 4));
  % Block order does not change port order.
  direct = m; direct.blocks(2).type = 'Gain'; direct.blocks(2).value = 1;
  direct.sample_times(2,:) = [0 0];
  direct.blocks(5) = direct.blocks(1); direct.blocks(5).value = 2;
  direct.blocks(6) = direct.blocks(3); direct.blocks(6).value = 1;
  direct.blocks(3).value = 2;
  direct.sample_times(5:6,:) = 0;
  direct.edges(end+1,:) = [5 6];
  direct.inputs{2} = ob_input_signal ([0; .5], [1; 0]);
  log = ob_raspi_run (direct, t, [17 22], [27 23]);
  assert (log.outputs, log.inputs(:,[2 1]));
  % Hidden model clock hits see held samples, not future sampled input.
  log = ob_raspi_run (m, [0 .5 1], 17, 27);
  assert (log.outputs, [0;0;1]);
  % Source-only (output pin) and acquisition-only (input pin) models.
  one = ob_example (); one.blocks = one.blocks(1:2);
  one.blocks(1).type = 'Constant'; one.blocks(1).value = 1;
  one.blocks(2).type = 'Outport'; one.blocks(2).value = 1; one.edges = [1 2];
  log = ob_raspi_run (one, 0, [], 22); assert (log.outputs, 1);
  m_in = m; m_in.blocks(3).type = 'Scope'; m_in.blocks(3).value = [];
  log = ob_raspi_run (m_in, t, 17, []); assert (size (log.outputs), [5 0]);
  % Hardware permissions are never taken from a shared diagram.
  m.board = 123; m.allow_writes = true;
  log = ob_raspi_run (m, t, 17, 27); assert (strcmp (log.mode, 'mock'));
  check (@() ob_raspi_run (m, t, 17, 17), 'RaspiPins');
  check (@() ob_raspi_run (m, t, -1, 27), 'RaspiPins');
  check (@() ob_raspi_run (m, [0 0], 17, 27), 'RaspiTimes');
  check (@() ob_raspi_run (m, t, 17, [27 22]), 'RaspiPorts');
  check (@() ob_raspi_run (m, t, 17, 27, struct ('allow_writes', true)), 'RaspiOptions');
  check (@() ob_raspi_run (m, t, 17, 27, struct ('board', 'localhost')), 'RaspiBoard');
  check (@() ob_raspi_run (m, t, 17, 27, struct ('borad', 'oops')), 'RaspiOptions');
  bad = m; bad.inputs{1} = ob_input_signal (0, -1);
  check (@() ob_raspi_run (bad, t, 17, 27), 'RaspiBit');
  one.blocks(1).value = [1 1];
  check (@() ob_raspi_run (one, t, [], 27), 'RaspiBit');
  % Exercise the same live loop with no sockets and no raspi package.
  b = ob_test_gpio_board ();
  relay = m; relay.blocks(2).type = 'Gain'; relay.blocks(2).value = 1;
  relay.sample_times(2,:) = [0 0]; ticks = [0 .001 .002];
  check (@() ob_raspi_loop (relay,ticks,17,27,true,false,b), 'RaspiWritesDisabled');
  check (@() ob_raspi_loop (relay,ticks,17,9,true,true,b), 'RaspiPins');
  assert (isempty (b.configured) && isempty (b.written));
  b.modes{28} = 'digitaloutput';
  check (@() ob_raspi_loop (relay,ticks,17,27,true,true,b), 'RaspiPinBusy');
  assert (isempty (b.configured)); b.modes{28} = 'unset';
  live = ob_raspi_loop (relay,ticks,17,27,true,true,b);
  assert (b.count, 3); assert (b.written, [27 0;27 1;27 0]);
  assert (live.inputs, live.outputs); assert (strcmp (live.mode, 'live'));
  assert (numel (live.elapsed), 3); assert (isequal (b.modes([18 28]), {'unset','unset'}));
  b = ob_test_gpio_board (); b.bits = -6;
  check (@() ob_raspi_loop (relay,0,17,27,true,true,b), 'RaspiBit');
  assert (isempty (b.written) && all (cell2mat (b.configured(:,1)) == 17));
  b = ob_test_gpio_board (); b.fail_write = true;
  try
    ob_raspi_loop (relay,0,17,27,true,true,b); error ('expected write failure');
  catch err
    assert (strcmp (err.identifier, 'fake:WriteFailure'));
  end_try_catch
  assert (isequal (b.configured(end-3:end,:), ...
          {27,'digitalinput';27,'unset';17,'digitalinput';17,'unset'}));
  pair = relay;
  pair.blocks(5) = pair.blocks(3); pair.blocks(5).value = 2;
  pair.sample_times(5,:) = 0; pair.edges(end+1,:) = [2 5];
  b = ob_test_gpio_board (); b.fail_output = 23;
  try
    ob_raspi_loop (pair,0,17,[27 23],true,true,b);
    error ('expected configuration failure');
  catch err
    assert (strcmp (err.identifier,'fake:ConfigureFailure'));
  end_try_catch
  assert (isempty (b.written) && all (strcmp (b.modes,'unset')));
  b = ob_test_gpio_board (); b.fail_release = 23;
  prior = warning ('query','octave_blocks:RaspiRelease');
  unwind_protect
    warning ('error','octave_blocks:RaspiRelease');
    check (@() ob_raspi_loop (pair,0,17,[27 23],true,true,b), 'RaspiRelease');
    assert (isequal (b.modes([18 28]), {'unset','unset'}));
    assert (strcmp (b.modes{24},'digitaloutput'));
    b = ob_test_gpio_board (); b.fail_write = true; b.fail_release = 23;
    try
      ob_raspi_loop (pair,0,17,[27 23],true,true,b);
      error ('expected write failure');
    catch err
      assert (strcmp (err.identifier,'fake:WriteFailure'));
    end_try_catch
    assert (isequal (b.modes([18 28]), {'unset','unset'}));
  unwind_protect_cleanup
    warning (prior.state,'octave_blocks:RaspiRelease');
  end_unwind_protect
  disp ('Raspberry Pi digital GPIO mock and transport-double checks passed');
endfunction

function check (fun, code)
  try
    fun ();
  catch err
    assert (strcmp (err.identifier, ['octave_blocks:' code]), '%s: %s', err.identifier, err.message);
    return;
  end_try_catch
  error ('test_ob_raspi_run: missing error %s', code);
endfunction
