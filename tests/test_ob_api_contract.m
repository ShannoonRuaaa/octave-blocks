function test_ob_api_contract ()
  test_path_cleanup = ob_test_setup ();
  root = fileparts (fileparts (mfilename ('fullpath')));
  % A complete inventory is useful before any 1.0 stability promise is made.
  documented = regexp (fileread (fullfile (root, 'doc', 'API.md')), ...
                       '(?m)^\| `(\w+)` \| (stable|candidate|experimental) \|', 'tokens');
  names = cellfun (@(item) item{1}, documented, 'uniformoutput', false);
  installed = {};
  for folder = {'inst', 'inst/examples', 'inst/simulink'}
    files = dir (fullfile (root, folder{1}, '*.m'));
    for file = files'
      [unused, name] = fileparts (file.name);
      if (! strcmp (name, 'Contents')), installed{end+1} = name; endif
    endfor
  endfor
  assert (sort (names), sort (installed));
  for name = {'octave_blocks', 'ob_save_model', 'ob_load_model'}
    assert (! isempty (strtrim (help (name{1}))));
  endfor
  r = ob_run (ob_oscillator (), 0:0.1:1);
  fields = {'t', 'values', 'flat_values', 'order', 'solver', 'solver_options', ...
            'integration_steps', 'signal_map', 'block_paths', 'compiled_model', ...
            'inputs', 'sample_hits', 'sample_times', 'events'};
  assert (all (isfield (r, fields)));
  assert (size (ob_scope_data (r, 4)), [numel(r.t) 1]);
  % Every field documented in API.md's "Data structures" tables exists.
  api = fileread (fullfile (root, 'doc', 'API.md'));
  for name = documented_fields (api, 'Result field')
    assert (isfield (r, name{1}), 'API.md documents ob_run result field %s', name{1});
  endfor
  model = ob_oscillator ();
  for name = documented_fields (api, 'Model field')
    assert (isfield (model, name{1}) || any (strcmp (name{1}, {'inputs', 'sample_times', 'execution'})), ...
            'API.md documents model field %s', name{1});
  endfor
  addpath (fullfile (root, 'inst', 'simulink'));
  ob_simulink ('bdclose', 'all');
  unwind_protect
    new_system ('contract');
    add_block ('simulink/Sources/Constant', 'contract/C');
    add_block ('simulink/Sinks/Out1', 'contract/Out1');
    add_block ('simulink/Sinks/Scope', 'contract/Scope');
    add_line ('contract', 'C/1', 'Out1/1'); add_line ('contract', 'C/1', 'Scope/1');
    out = sim ('contract', 'StopTime', '1', 'FixedStep', '0.5');
    for name = documented_fields (api, 'Output field')
      assert (isfield (out, name{1}), 'API.md documents sim output field %s', name{1});
    endfor
    for name = {'ModelName', 'Solver', 'IntegrationSteps', 'Events', 'ModelInfo', 'TimingInfo', ...
                'Accelerated', 'ExecutionInfo'}
      assert (isfield (out.SimulationMetadata, name{1}), 'SimulationMetadata.%s', name{1});
    endfor
    out = sim ('contract', 'StopTime', '1', 'FixedStep', '0.5', 'SaveFormat', 'Dataset');
    dataset = out.yout;
    assert (all (isfield (dataset, {'Name', 'numElements', 'Elements', 'getElement', 'get', 'getElementNames'})));
    element = dataset.getElement (1);
    assert (all (isfield (element, {'Name', 'PropagatedName', 'BlockPath', 'PortType', 'PortIndex', 'Values'})));
    assert (all (isfield (element.Values, {'Name', 'Time', 'Data', 'IsTimeFirst', 'Length'})));
  unwind_protect_cleanup
    ob_simulink ('bdclose', 'all');
  end_unwind_protect

  if (! any (strcmp (available_graphics_toolkits (), 'qt')))
    identifier = '';
    try
      octave_blocks ();
    catch err
      identifier = err.identifier;
    end_try_catch
    assert (strcmp (identifier, 'octave_blocks:QtUnavailable'));
  else
    disp ('Qt is available; headless preflight rejection is not exercised in this session');
  endif
  % Interpreted ode45 uses ob_dormand_prince on every Octave version; its
  % agreement with exported and accelerated C is test_ob_ode45_agreement.
  disp ('API inventory, reachable help, runtime result fields and Qt preflight passed');
endfunction

function names = documented_fields (api, header)
  % Backticked names in the first column of the API.md table whose header
  % starts with HEADER.
  table = regexp (api, ['\| ' header ' \|[^\n]*\n\|[^\n]*\n((?:\|[^\n]*\n)+)'], 'tokens', 'once');
  assert (! isempty (table), 'test_ob_api_contract: no "%s" table in API.md', header);
  rows = regexp (table{1}, '(?m)^\| `(\w+)` \|', 'tokens');
  names = cellfun (@(c) c{1}, rows, 'UniformOutput', false);
  assert (! isempty (names));
endfunction
