function test_ob_observer_noise ()
  % Independent MATLAB R2026b matrix solves. Form [W S; S' V] by
  % interpolating J*[Q N; N' R]*J' with J=[G 0; H I] at each stage.
  % ode45, RelTol 1e-12, AbsTol 1e-14, L=(P*C'+S)/V.
  A = [-.9 .1;0 -.7]; B = [.1;.3]; C = [1 .2;-.3 1]; D = [.2;-.1];
  alt = struct ('Q',1,'R',[2 -.1;-.1 .4],'N',[.2 .1]);
  d = struct ('P0',[2 .4;.4 1],'Q',.6,'R',[1 .3;.3 .7], ...
              'G',[.5;.2],'H',[.1;-.2],'N',[.1 -.03],'alternate',alt);
  m = ob_luenberger_observer (A,B,C,D,d,[1;-.5]);
  m.inputs = {ob_input_signal(0,[2 3 -1],[3 1]), ob_input_signal([0 1],[0;1],[],'linear')};
  ob_check_diagram (m);
  t = [0 .1 .25 .5 .8 1];
  ref = [
    1 -.5 2 .4 .4 1
    1.214668780516809 -.3636098519097369 1.360871086388952 .3204732261389437 .3204732261389437 .7892116616434095
    1.309967093572042 -.2068774585955721 .8789961185667654 .2406045788814373 .2406045788814373 .5709957508247132
    1.277715017932384 -.01725261765561412 .5065557042908178 .1623273886743378 .1623273886743378 .3527492101865026
    1.15576773689103 .1462329140320552 .310248862371673 .113138945174294 .113138945174294 .211353931948268
    1.06676975805517 .2312441910509328 .2438534957405772 .09457595382072327 .09457595382072327 .1550392141792122];
  cov = find (strcmp ({m.blocks.name}, 'Error covariance'));
  for solver = {'rk4','ode45'}
    opts = struct ('solver',solver{1},'maxstep',.005);
    for run = {@ob_run, @ob_accelerate}
      r = run{1} (m, t, opts);
      for k = 1:numel (t)
        assert ([r.values{k,end}; r.values{k,cov}(:)], ref(k,:)', 1e-8);
      endfor
    endfor
  endfor
  % Batch updates with weights 0, .5, 1, .25. Out-of-range inputs
  % saturate and an off-clock change cannot update the held output.
  d.type = 'current';
  m = ob_luenberger_observer (abs(A), B, C, D, d, [1;-.5], [.1 0], 'split');
  m.inputs = {ob_input_signal(0,2),ob_input_signal(0,[3 -1],[2 1]), ...
              ob_input_signal([0 .07 .2 .28],[-1;.5;2;.25])};
  ob_check_diagram (m);
  ref = [2.123316248168946 -.2477919380334828
         2.229240709060938 .3329812661149096
         2.244301762335433 .6994471846350333
         2.457050623889309 1.098714364397601];
  for run = {@ob_run, @ob_accelerate}
    r = run{1} (m, [0 .08 .1 .2 .29 .3]);
    assert ([r.values{:,end}], ref([1 1 2 3 3 4],:)', 1e-10);
  endfor
  fail ("ob_luenberger_observer(A,B,C,D,rmfield(d,'P0'),[],[.1 0])", 'requires P0');
  d.alternate.R = -eye(2);
  fail ("ob_luenberger_observer(A,B,C,D,d,[],[.1 0])", 'semidefinite');
  % Tracked command integrates to .2 before the first update. The
  % second hit has P=1 and R=3, so the corrected estimate is .4.
  d = struct ('P0',0,'Q',1,'R',1,'type','current','alternate',struct('Q',2,'R',3));
  m = ob_luenberger_observer (0,1,1,0,d,[],[.2 0],'split','track-input');
  m.inputs = {ob_input_signal([0 .1],[0;2]),ob_input_signal(0,1),ob_input_signal([0 .15],[0;1])};
  for run = {@ob_run, @ob_accelerate}
    r = run{1} (m, [0 .15 .2], struct ('solver','ode45','maxstep',.005));
    assert ([r.values{:,end}], [0 0 .4], 1e-9);
  endfor
  disp ('Continuous and sampled noise blending passed');
endfunction
