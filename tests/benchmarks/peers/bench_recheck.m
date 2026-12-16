% From comparison/peico with Peico ff79b74 checked out at source/
addpath ("source/inst", "source/src");
for case_id = 1:4
  osc = any (case_id == [1, 3]);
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
    m = peico_model_add (m, "Sum", [220 30], "name", "e", "signs", ifelse(case_id == 4, "++", "+-"));
    m = peico_model_connect (m, "u", 1, "e", 1);
    if case_id == 4
      m = peico_model_add (m, "Gain", [120 80], "name", "negative", "K", "-1");
      m = peico_model_connect (m, "x", 1, "negative", 1);
      m = peico_model_connect (m, "negative", 1, "e", 2);
    else
      m = peico_model_connect (m, "x", 1, "e", 2);
    endif
    m = peico_model_connect (m, "e", 1, "x", 1);
  endif
  m = peico_model_add (m, "ToWorkspace", [320 30], "name", "sink", "variable", "x");
  m = peico_model_connect (m, "x", 1, "sink", 1);
  if case_id == 3
    last = "x";
    for n = 1:20
      name = sprintf ("extra%d", n);
      m = peico_model_add (m, "Gain", [100*n 150], "name", name, "K", "1.01");
      m = peico_model_connect (m, last, 1, name, 1);
      last = name;
    endfor
  endif
  m.settings.tstop = 20;
  m.settings.h = .01;
  m.settings.solver = "rk4";
  for j = 1:6
    t0 = tic ();
    r = peico_sim (m, "plot", false, "workspace", false, "tstop", 20, "h", .01, "solver", "rk4");
    dt(j) = toc (t0);
    kernel(j) = r.info.elapsed;
    t = r.x.time(:); y = r.x.data(:);
    if osc, expected = cos (t); else, expected = 1-exp (-t); endif
    err = max (abs (expected-y));
    printf ("osc=%d run=%d n=%d final_t=%.17g final_x=%.17g error=%.11g total=%.9g engine=%.9g\n", osc, j, numel (t), t(end), y(end), err, dt(j), kernel(j));
    assert (numel (t) == 2001 && max (abs (t-(0:.01:20)')) < 1e-10 && err < 2e-9);
  endfor
  C = peico_compile (m);
  printf ("case=%d compiled_blocks=%d ", case_id, numel(C.name));
  if case_id == 3, assert (numel(C.name) == 24 && any(strcmp(C.name, "extra20"))); endif
  printf ("median total=%.9g engine=%.9g seconds\n", median (dt(2:end)), median (kernel(2:end)));
endfor
