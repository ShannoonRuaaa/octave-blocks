function test_ob_codegen_prefix ()
  % Verify multi-model C99 linking using build.symbol_prefix across flat
  % RK4, conditional/event ode45, and SUNDIALS IDA ode15s exports.
  dir = tempname ();
  mkdir (dir);
  cleanup = onCleanup (@() remove_dir (dir));

  plant_c = fullfile (dir, 'plant.c');
  ctrl_c  = fullfile (dir, 'ctrl.c');
  obs_c   = fullfile (dir, 'obs.c');
  plant_o = fullfile (dir, 'plant.o');
  ctrl_o  = fullfile (dir, 'ctrl.o');
  obs_o   = fullfile (dir, 'obs.o');
  main_c  = fullfile (dir, 'main.c');
  bin     = fullfile (dir, 'combined');

  % 1. Flat RK4 oscillator with prefix plant_
  p_info = ob_codegen (ob_oscillator (), plant_c, [0 1 0.1], ...
    struct ('solver', 'rk4'), struct ('standalone', false, 'symbol_prefix', 'plant_'));
  assert (strcmp (p_info.symbol_prefix, 'plant_'));

  % 2. Conditional/event ode45 window with prefix ctrl_
  [cm, copts] = ob_continuous_control_example ();
  copts.solver = 'ode45'; copts.maxstep = 0.25;
  c_info = ob_codegen (cm, ctrl_c, [0 1 0.1], copts, ...
    struct ('standalone', false, 'symbol_prefix', 'ctrl_'));
  assert (strcmp (c_info.symbol_prefix, 'ctrl_'));

  % 3. Stiff ode15s oscillator with prefix obs_
  o_info = ob_codegen (ob_oscillator (), obs_c, [0 1 0.1], ...
    struct ('solver', 'ode15s', 'reltol', 1e-7, 'abstol', 1e-9), ...
    struct ('standalone', false, 'symbol_prefix', 'obs_'));
  assert (strcmp (o_info.symbol_prefix, 'obs_'));

  % Invalid prefix is rejected cleanly before writing.
  try
    ob_codegen (ob_oscillator (), fullfile (dir, 'bad.c'), [0 1 0.1], ...
      struct ('solver', 'rk4'), struct ('standalone', false, 'symbol_prefix', '1bad'));
    error ('Expected invalid symbol_prefix error');
  catch err
    assert (strcmp (err.identifier, 'ob_codegen:InvalidOption'));
  end_try_catch

  % Compile all three separately under strict C99 and inspect exported symbols.
  run_cmd (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -c "%s" -o "%s"', plant_c, plant_o));
  run_cmd (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror -c "%s" -o "%s"', ctrl_c, ctrl_o));
  [ms, mout] = system ('mpicc --showme:compile 2>/dev/null');
  mpi_c = ''; mpi_l = '';
  if (ms == 0)
    mpi_c = strtrim (mout);
    [~, ml] = system ('mpicc --showme:link 2>/dev/null');
    mpi_l = strtrim (ml);
  endif
  run_cmd (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror %s -c "%s" -o "%s"', mpi_c, obs_c, obs_o));

  % Ensure zero unprefixed ob_ globals leaked from any object file.
  for obj = {plant_o, ctrl_o, obs_o}
    syms = run_cmd (sprintf ('nm -g --defined-only "%s"', obj{1}));
    assert (isempty (regexp (syms, '(^|\s)[A-Z] ob_', 'once')), ...
            sprintf ('unprefixed ob_ symbol leaked in %s:\n%s', obj{1}, syms));
  endfor

  % Link all three models into one executable and compare against Octave.
  p_ref = ob_run (ob_oscillator (), [0 1], struct ('solver', 'rk4'));
  c_ref = ob_run (cm, [0 0.2 0.7 1], copts);
  p_val = ob_scope_data (p_ref, 3)(end);
  c_val = ob_scope_data (c_ref, 6)(end);

  driver_text = build_driver (plant_c, ctrl_c, obs_c, p_info.offsets(3), c_info.offsets(6), o_info.offsets(3));
  fid = fopen (main_c, 'wb'); fwrite (fid, driver_text, 'char'); fclose (fid);
  [s_flags] = strjoin (o_info.link_flags, ' ');
  run_cmd (sprintf ('gcc -std=c99 -O2 -Wall -Wextra -Werror %s "%s" "%s" "%s" "%s" %s %s -lm -o "%s"', ...
           mpi_c, main_c, plant_c, ctrl_c, obs_c, s_flags, mpi_l, bin));
  out = strtrim (run_cmd (sprintf ('"%s"', bin)));
  vals = str2double (strsplit (out));
  assert (numel (vals) == 3);
  assert (abs (vals(1) - p_val) < 1e-11);
  assert (abs (vals(2) - c_val) < 1e-9);
  assert (abs (vals(3) - (-cos (1.0))) < 1e-6);
  disp ('Multi-model C99 symbol namespacing (RK4 + ode45 event + ode15s IDA) passed');
endfunction

function text = build_driver (plant_c, ctrl_c, obs_c, p_off, c_off, o_off)
  % Extract each model struct typedef + extern prototypes without pulling in
  % static definitions, verifying exact binary ABI compatibility when linked.
  text = [
    '#include <stddef.h>' char(10) ...
    '#include <stdio.h>' char(10) ...
    extract_struct(plant_c, 'plant_') ...
    extract_struct(ctrl_c, 'ctrl_') ...
    extract_struct(obs_c, 'obs_') ...
    'int main(void) {' char(10) ...
    '  plant_model p; ctrl_model c; obs_model o;' char(10) ...
    '  if (plant_model_init(&p, 0.0) || plant_model_step(&p, 1.0)) return 1;' char(10) ...
    '  if (ctrl_model_init(&c, 0.0) || ctrl_model_step(&c, 1.0)) return 2;' char(10) ...
    '  if (obs_model_init(&o, 0.0) || obs_model_step(&o, 1.0)) return 3;' char(10) ...
    sprintf('  printf("%%.17g %%.17g %%.17g\\n", p.value[%d], c.value[%d], o.value[%d]);\n', p_off, c_off, o_off) ...
    '  return 0;' char(10) ...
    '}' char(10)];
endfunction

function decl = extract_struct (path, prefix)
  src = fileread (path);
  % Find the typedefs/enums up to the end of `<prefix>model;`, stripping static
  % function definitions if any appear earlier (keep only enum/typedef lines
  % needed by the struct).
  stop = strfind (src, ['} ' prefix 'model;']);
  head = src(1:stop(1) + length (prefix) + 8);
  % Keep everything from the first enum before typedef struct through } prefix_model;
  % Simplest exact test: compile a small object with the typedefs extracted via lines.
  lines = strsplit (head, char (10));
  keep = {};
  in_struct = false;
  for k = 1:numel (lines)
    ln = lines{k};
    if (strncmp (ln, '#include ', 9)), continue; endif
    if (! isempty (regexp (ln, '^enum \{ .* \};$', 'once')))
      keep{end+1} = ln;
    elseif (! isempty (regexp (ln, '^typedef (enum|int|double) ', 'once')))
      keep{end+1} = ln;
    elseif (! isempty (regexp (ln, '^typedef struct \{', 'once')))
      keep{end+1} = ln;
      if (isempty (regexp (ln, '\} [A-Za-z0-9_]+;$', 'once')))
        in_struct = true;
      endif
    elseif (in_struct)
      keep{end+1} = ln;
      if (! isempty (strfind (ln, '};')) || ! isempty (regexp (ln, '^\} [A-Za-z0-9_]+;$', 'once')))
        in_struct = false;
      endif
    elseif (! isempty (regexp (ln, '^#define ', 'once')))
      keep{end+1} = ln;
    endif
  endfor
  decl = [strjoin(keep, char (10)) char(10) ...
          sprintf('extern int %smodel_init(%smodel *m, double t);\n', prefix, prefix) ...
          sprintf('extern int %smodel_step(%smodel *m, double t);\n', prefix, prefix)];
endfunction

function out = run_cmd (cmd)
  [status, out] = system (cmd);
  assert (status == 0, sprintf ('command failed (%d): %s\n%s', status, cmd, out));
endfunction

function remove_dir (d)
  if (exist (d, 'dir'))
    confirm = confirm_recursive_rmdir (false);
    rmdir (d, 's');
    confirm_recursive_rmdir (confirm);
  endif
endfunction
