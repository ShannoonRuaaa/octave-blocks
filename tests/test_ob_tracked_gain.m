function test_ob_tracked_gain ()
  if (! exist ('place', 'file')), pkg load control; endif
  A = [-2 -1; 1 0];
  C = [0 1];
  poles = [.25 .5];
  [~, L] = ob_luenberger_observer (A, [1;0], C, 0, struct ('poles', poles), ...
                                    [], [.1 0], 'split', 'track-input');
  assert (sort (eig (expm(.1*A) - L*C)), poles(:), 1e-10);
endfunction
