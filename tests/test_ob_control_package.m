function test_ob_control_package (reference = '')
  % Run separately with the optional GNU Octave control package installed.
  % Pass the MAT file from reference_ob_control_matlab for live parity data.
  cleanup = ob_test_setup ();
  g = ob_export_control (ob_state_space (-2, 1, 1, 0));
  assert (isa (g, 'ss'));
  A = [-2 1; -1 -3]; B = [1 .2; -.5 2]; C = [1 0; .25 1]; D = diag ([.1 -.2]);
  x0 = [.5; -.25];
  plant = ss (A, B, C, D, 'name', 'plant', 'inname', {'u'; 'v'}, ...
              'outname', {'y'; 'z'}, 'stname', {'p'; 'q'});
  % Exercise the package algorithms on exported objects without adding
  % alternative implementations or reducing the imported diagram.
  exported = ob_export_control (ob_import_control (plant));
  K = lqr (exported, eye (2), eye (2));
  assert (all (real (eig (A - B*K)) < 0));
  K = place (exported, [-4 -5]);
  assert (sort (eig (A - B*K)), [-5; -4], 1e-10);
  recovered = d2c (c2d (exported, .05), 'zoh');
  assert (freqresp (recovered, [.2 2]), freqresp (plant, [.2 2]), 1e-10);
  reduced = minreal (ob_export_control (ob_transfer_function ([1 1], [1 3 2])));
  assert (rows (reduced.a), 1);
  assert (dcgain (reduced), .5, 1e-10);
  for sys = {plant, c2d(plant, .05), ss(A,B,C,zeros(2)), ss(D), ...
             ss(zeros(0),zeros(0,2),zeros(2,0),D,.2), ss(.9,.1,2,0,.1)}
    s = sys{1};
    m = ob_import_control (s);
    h = ob_export_control (m);
    for key = {'a', 'b', 'c', 'd', 'tsam', 'inname', 'outname', 'stname', 'name'}
      assert (get (h, key{1}), get (s, key{1}));
    endfor
  endfor
  for sys = {tf([2 1],[1 3 2]), tf([.2 .1],[1 -.7],.1), zpk([],[-2 -3],4), ...
             feedback(pid(2,1)*tf(1,[1 3 2]),1)}
    m = ob_import_control (sys{1});
    h = ob_export_control (m, 'tf');
    w = [.1 1 3 10];
    assert (isa (h, 'tf'));
    assert (h.tsam, sys{1}.tsam);
    assert (freqresp (h, w), freqresp (sys{1}, w), 1e-9);
  endfor
  m = ob_import_control (plant, x0);
  m.blocks(4).value(1,1) = -5;
  m.blocks(4).name = 'edited'; m.blocks(4).x = .6;
  m.edges = flipud (m.edges);
  file = [tempname() '.mat'];
  unwind_protect
    ob_save_model (file, m, [0 1 .01]);
    [s, info] = ob_export_control (ob_load_model (file));
    assert (s.a(1,1), -5); assert (info.x0, x0); assert (s.name, 'plant');
  unwind_protect_cleanup
    if (exist (file, 'file')), unlink (file); endif
  end_unwind_protect
  m.edges(1,1) = 6;
  fail ("ob_export_control (m)", "Exact export");
  fail ("ob_import_control (tf(1,[1 -.2],-1))", "sample period");
  fail ("ob_import_control (tf([1 2 3],[1 1]))", "proper");
  fail ("ob_import_control (dss(1,1,1,0,2))", "descriptor");
  fail ("ob_export_control (ob_discrete_state_space(.5,1,1,0,.1,0,.01))", "offset");
  m = ob_state_space (-1, 1, 1, 0);
  m.blocks(6).type = 'Saturation'; m.blocks(6).value = [-1 1];
  [h, info] = ob_export_control (m, 'ss', 'linearize', 2, 0);
  assert (h.c, 0); assert (info.y0, 1); assert (info.x0, 2);
  if (! isempty (reference))
    r = load (reference);
    s = ss (r.A, r.B, r.C, r.D);
    z = c2d (s, r.Ts, 'zoh');
    z = ob_export_control (ob_import_control (z));
    assert (z.a, r.Ad, 1e-12); assert (z.b, r.Bd, 1e-12);
    continuous = trace (s, r.t, r.u, r.x0);
    discrete = trace (z, r.t, r.u, r.x0);
    transfer = trace (tf ([2 1], [1 3 2]), r.t, 1, []);
    assert (continuous, r.continuous, 1e-9); assert (discrete, r.discrete, 1e-11);
    assert (transfer, r.transfer, 1e-9);
    assert (continuous, r.yc, 1e-8); assert (discrete, r.yd, 1e-11);
    printf ('MATLAB %s, %d samples, max errors %.3g / %.3g / %.3g\n', ...
            r.release, numel (r.t), max (abs (continuous(:)-r.continuous(:))), ...
            max (abs (discrete(:)-r.discrete(:))), max (abs (transfer(:)-r.transfer(:))));
  endif
  disp ('Control package interchange checks passed');
endfunction

function y = trace (s, t, u, x0)
  m = ob_import_control (s, x0);
  m.inputs = {ob_input_signal(0, u(:)', [numel(u) 1])};
  result = ob_run (m, t);
  y = ob_scope_data (result, find (strcmp ({m.blocks.type}, 'Outport')));
endfunction
