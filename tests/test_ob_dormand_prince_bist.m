function test_ob_dormand_prince_bist ()
  cleanup = ob_test_setup ();
  [passed,total] = test (mfilename("fullpath"), "quiet");
  assert (total > 0 && passed == total);
  fprintf ("test_ob_dormand_prince_bist: %d/%d passed\n",passed,total);
endfunction

%!function dy = traced_rhs (t, y)
%!  global ob_bist_rhs_calls;
%!  ob_bist_rhs_calls(end+1,:) = [t y(:)'];
%!  dy = [y(2); -sin(y(1)) + 0.1*cos(3*t)];
%!endfunction

%!test
%! % Bit-identical to Octave 11.3's ode45 (the version it reproduces) on a
%! % nonlinear system, accepted steps and right-hand side calls included.
%! % Other Octave versions run it too; test_ob_ode45_agreement checks it
%! % against exported and accelerated C there.
%! if (strcmp (OCTAVE_VERSION, '11.3.0'))
%!   global ob_bist_rhs_calls;
%!   f = @traced_rhs;
%!   unwind_protect
%!     for config = {{1e-6, 1e-9, 0.7}, {1e-10, 1e-12, 0.05}, {1e-3, 1e-6, 2}}
%!       [r, a, m] = config{1}{:};
%!       ob_bist_rhs_calls = [];
%!       [t1, y1] = ode45 (f, [0.3 4.1], [1; 0], odeset ('RelTol', r, 'AbsTol', a, 'MaxStep', m, 'Refine', 1));
%!       expected = ob_bist_rhs_calls;
%!       ob_bist_rhs_calls = [];
%!       [t2, y2] = ob_dormand_prince (f, 0.3, 4.1, [1; 0], r, a, m);
%!       assert (isequal (t1, t2) && isequal (y1, y2));
%!       assert (! isempty (expected) && isequal (expected, ob_bist_rhs_calls));
%!     endfor
%!   unwind_protect_cleanup
%!     clear global ob_bist_rhs_calls;
%!   end_unwind_protect
%!   [t1, y1] = ode45 (@(t, y) -2*y, [0 1], 1, odeset ('RelTol', 1e-8, 'AbsTol', 1e-10, 'MaxStep', 1, 'Refine', 1));
%!   [t2, y2] = ob_dormand_prince (@(t, y) -2*y, 0, 1, 1, 1e-8, 1e-10, 1);
%!   assert (isequal (t1, t2) && isequal (y1, y2));
%! endif

%!test
%! % A monitor stop ends integration after the stopping step, as OutputFcn
%! % does (on Octave 11.3, exactly as its ode45 does).
%! stop_after = @(t, y, flag) isempty (flag) && t > 0.5;
%! [t2, y2] = ob_dormand_prince (@(t, y) cos (t) * y, 0, 2, [1; 2], 1e-6, 1e-9, 0.1, stop_after);
%! assert (t2(end) > 0.5 && t2(end-1) <= 0.5);
%! if (strcmp (OCTAVE_VERSION, '11.3.0'))
%!   options = odeset ('RelTol', 1e-6, 'AbsTol', 1e-9, 'MaxStep', 0.1, 'Refine', 1, 'OutputFcn', stop_after);
%!   [t1, y1] = ode45 (@(t, y) cos (t) * y, [0 2], [1; 2], options);
%!   assert (isequal (t1, t2) && isequal (y1, y2));
%! endif
