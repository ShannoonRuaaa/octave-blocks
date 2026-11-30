function test_ob_help_text ()
  % Help text of the proposed stable API (doc/API.md "candidate" and
  % "stable" entries): `help NAME` gives a usage line (the name followed by
  % its argument list), and paragraphs that start with "Inputs", "Outputs"
  % and "Example". ob_run documents every option and every result field.
  test_path_cleanup = ob_test_setup ();
  root = fileparts (fileparts (mfilename ('fullpath')));
  addpath (fullfile (root, 'inst', 'simulink'));
  entries = regexp (fileread (fullfile (root, 'doc', 'API.md')), ...
                    '(?m)^\| `(\w+)` \| (candidate|stable) \|', 'tokens');
  names = cellfun (@(item) item{1}, entries, 'UniformOutput', false);
  assert (numel (names) > 50, 'test_ob_help_text: no API inventory found');
  failures = {};
  for k = 1:numel (names)
    text = help (names{k});
    missing = {};
    if (isempty (regexp (text, [names{k} '\s*\('], 'once')))
      missing{end+1} = 'usage line';
    endif
    for section = {'Inputs', 'Outputs', 'Example'}
      if (isempty (regexp (text, ['(?im)^\s*' section{1}], 'once')))
        missing{end+1} = section{1};
      endif
    endfor
    if (! isempty (missing))
      failures{end+1} = sprintf ('%s: %s', names{k}, strjoin (missing, ', '));
    endif
  endfor
  text = help ('ob_run');
  options = fieldnames (ob_solver_options ())';
  result = fieldnames (ob_run (ob_oscillator (), 0:0.5:1))';
  for field = [options result]
    if (isempty (regexp (text, ['\<' field{1} '\>'], 'once')))
      failures{end+1} = sprintf ('ob_run: help does not name ''%s''', field{1});
    endif
  endfor
  if (! isempty (failures))
    error ('test_ob_help_text: %d problem(s):\n  %s', numel (failures), strjoin (failures, "\n  "));
  endif
  printf ('Help text: %d API functions give usage, inputs, outputs and an example; ob_run names %d options and %d result fields\n', ...
          numel (names), numel (options), numel (result));
endfunction
