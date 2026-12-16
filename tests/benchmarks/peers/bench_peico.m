% From comparison/peico with Peico ff79b74 checked out at source/
addpath ("source/inst", "source/src");
for osc = [1, 0]
  m = peico_model_new ("comparison");
  m = peico_model_add (m, "Integrator", [20 30], "name", "x", "x0", num2str (osc));
  if osc
    m = peico_model_add (m, "Gain", [120 30], "name", "a", "K", "-1");
    m = peico_model_add (m, "Integrator", [220 30], "name", "v");
    m = peico_model_connect (m, "x", 1, "a", 1);
    m = peico_model_connect (m, "a", 1, "v", 1);
    m = peico_model_connect (m, "v", 1, "x", 1);
  else
    m = peico_model_add (m, "Constant", [120 30], "name", "u", "value", "1");
    m = peico_model_add (m, "Sum", [220 30], "name", "e", "signs", "+-");
    m = peico_model_connect (m, "u", 1, "e", 1);
    m = peico_model_connect (m, "x", 1, "e", 2);
    m = peico_model_connect (m, "e", 1, "x", 1);
  endif
  m = peico_model_add (m, "ToWorkspace", [320 30], "name", "sink", "variable", "x");
  m = peico_model_connect (m, "x", 1, "sink", 1);
  for j = 1:6
    t0 = tic ();
    r = peico_sim (m, "plot", false, "workspace", false, "tstop", 20, "h", .01, "solver", "rk4");
    dt(j) = toc (t0);
    kernel(j) = r.info.elapsed;
    t = r.x.time(:); y = r.x.data(:);
    if osc, expected = cos (t); else, expected = 1-exp (-t); endif
    err = max (abs (expected-y));
    printf ("osc=%d run=%d n=%d final_t=%.17g final_x=%.17g error=%.6g total=%.9g engine=%.9g\n", osc, j, numel (t), t(end), y(end), err, dt(j), kernel(j));
    assert (numel (t) == 2001 && max (abs (t-(0:.01:20)')) < 1e-10 && err < 2e-9);
  endfor
  printf ("median total=%.9g engine=%.9g seconds\n", median (dt(2:end)), median (kernel(2:end)));
endfor
