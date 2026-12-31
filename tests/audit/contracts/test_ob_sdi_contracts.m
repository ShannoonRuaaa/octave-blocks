function test_ob_sdi_contracts ()
  % Run in a fresh Octave process after ob_setup ('simulink').
  assert (Simulink.sdi.getRunCount () == 0);
  cleanup = onCleanup (@() Simulink.sdi.clear ());
  [base, ~, a] = Simulink.sdi.createRun ('base', 'namevalue', 'x', [0 0; 1 1]);
  [other, ~, b] = Simulink.sdi.createRun ('other', 'namevalue', 'y', [0 0; 1 1]);
  assert (! matched (Simulink.sdi.compareRuns (base, other)));
  assert (! matched (Simulink.sdi.compareRuns (base, Simulink.sdi.createRun ('empty'))));
  assert (matched (Simulink.sdi.compareSignals (a, b)));

  [fine, ~, c] = Simulink.sdi.createRun ('fine', 'namevalue', 'x', [0 0; .5 .5; 1 1]);
  assert (matched (Simulink.sdi.compareRuns (base, fine)));
  Simulink.sdi.addToRun (base, 'namevalue', 'x', [0 0; 1 1]);
  assert (! matched (Simulink.sdi.compareRuns (base, fine)));
  assert (! matched (Simulink.sdi.compareRuns (fine, base)));
  Simulink.sdi.addToRun (fine, 'namevalue', 'x', [0 0; 1 2]);
  assert (! matched (Simulink.sdi.compareRuns (base, fine)));

  baseline = Simulink.sdi.getSignal (a);
  constraint = Simulink.sdi.constraints.MatchesSignal (baseline);
  assert (constraint.satisfiedBy (Simulink.sdi.getSignal (c)));
  for val = {[2 0; 3 1], [0 0 0; 1 1 1], [], [0 0; 1 NaN]}
    sid = Simulink.sdi.addToRun (other, 'namevalue', 'candidate', val{1});
    assert (! matched (Simulink.sdi.compareSignals (a, sid)));
    assert (! constraint.satisfiedBy (Simulink.sdi.getSignal (sid)));
  endfor
  noisy = Simulink.sdi.addToRun (other, 'namevalue', 'noise', [0 0; 1 1.125]);
  assert (matched (Simulink.sdi.compareSignals (a, noisy, 'AbsTol', .125)));
  assert (! matched (Simulink.sdi.compareSignals (a, noisy, 'AbsTol', .125 - eps)));
  baseline.AbsTol = .125;
  assert (matched (Simulink.sdi.compareSignals (a, noisy)));
  assert (! matched (Simulink.sdi.compareSignals (a, noisy, 0)));
  for tol = {-1, NaN, Inf, [1 2], '1'}
    fail (@() Simulink.sdi.compareSignals (a, noisy, 'RelTol', tol{1}));
  endfor
  fail (@() Simulink.sdi.compareSignals (a, noisy, 'AbsToo', 0));
  fail (@() Simulink.sdi.compareSignals (a, noisy, 'AbsTol'));
  disp ('SDI comparison contracts passed');
endfunction

function fail (callback)
  try
    callback ();
  catch err
    assert (strcmp (err.identifier, 'ob_simulink:InvalidParameter'), err.message);
    return;
  end_try_catch
  error ('Expected an invalid parameter diagnostic');
endfunction

function result = matched (diff)
  result = diff.Match;
endfunction
