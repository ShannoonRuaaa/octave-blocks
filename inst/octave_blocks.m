function fig = octave_blocks (initial_model = ob_example ())
  ## -*- texinfo -*-
  ## @deftypefn {} {@var{fig} =} octave_blocks (@var{initial_model})
  ## Open the visual block diagram editor and return its figure handle.
  ## With no input, edit the Time--Gain--Scope example.  Otherwise,
  ## @var{initial_model} is a model struct or a Control package ss or tf
  ## object. Control objects open with a unit input on the first channel.
  ## Changes in the editor belong to the figure; use its Save button to persist
  ## them.  A Qt graphics session is required.
  ##
  ## Inputs:
  ##
  ## @table @var
  ## @item initial_model
  ## Model struct or Control object to open (default: @code{ob_example ()}).
  ## @end table
  ##
  ## Outputs:
  ##
  ## @table @var
  ## @item fig
  ## Handle of the editor figure.
  ## @end table
  ##
  ## Example:
  ##
  ## @example
  ## fig = octave_blocks (ob_oscillator ());
  ## @end example
  ## @seealso{ob_run, ob_load_model, ob_save_model, ob_import_control, ob_export_control}
  ## @end deftypefn

  if (! any (strcmp (available_graphics_toolkits (), 'qt')))
    error ('octave_blocks:QtUnavailable', ...
           ['octave_blocks: Qt graphics are unavailable in this build or session; ' ...
            'open a desktop GNU Octave session with Qt support']);
  endif
  config = [0 10 0.1];
  if (isa (initial_model, 'ss') || isa (initial_model, 'tf'))
    period = get (initial_model, 'tsam');
    initial_model = ob_import_control (initial_model);
    shape = initial_model.port_shapes{1};
    u = zeros (1, shape(1)); u(1) = 1;
    initial_model.inputs = {ob_input_signal(0, u, shape)};
    if (period > 0), config = [0 100*period period]; else config = [0 10 .01]; endif
  endif
  ob_validate_model (initial_model);
  fig = figure ("name", "Octave Blocks", "numbertitle", "off", ...
                "menubar", "none", "position", [120 100 1100 650], ...
                "closerequestfcn", @(src, evt) ob_close (src), ...
                "deletefcn", @ob_close_gpio_panel, ...
                "windowbuttondownfcn", @ob_pointer_select, ...
                "windowscrollwheelfcn", @ob_view, ...
                "windowkeypressfcn", @ob_view, ...
                "windowbuttonmotionfcn", @(src, evt) ob_drag (src), ...
                "windowbuttonupfcn", @(src, evt) ob_stop_drag (src));
  pi_menu = uimenu (fig, "label", "Raspberry Pi");
  uimenu (pi_menu, "label", "Add digital input", "callback", ...
          @(src, evt) ob_action (src, "raspi_add", "Inport"));
  uimenu (pi_menu, "label", "Add digital output", "callback", ...
          @(src, evt) ob_action (src, "raspi_add", "Outport"));
  uimenu (pi_menu, "label", "Map pins and run...", "callback", ...
          @(src, evt) ob_raspi_panel (ancestor (src, "figure")));
  uimenu (pi_menu, "label", "Button to LED example (offline)", "separator", "on", ...
          "callback", @(src, evt) ob_action (src, "example_raspi", ""));
  control = uimenu (fig, "label", "Control and electronics");
  templates = {"PID Controller", "Discrete PID", "Luenberger Observer", ...
               "RC Low Pass", "Series RLC", "DC Motor"};
  for k = 1:numel (templates)
    uimenu (control, "label", templates{k}, ...
            "callback", @(src, evt) ob_action (src, "add", templates{k}));
  endfor
  uimenu (control, "label", "Sampled feedback demo", "separator", "on", ...
          "callback", @(src, evt) ob_action (src, "example_hybrid", ""));
  uimenu (control, "label", "Observer feedback demo", ...
          "callback", @(src, evt) ob_action (src, "example_observer", ""));
  uimenu (control, "label", "Check dimensions and direct loops", ...
          "callback", @(src, evt) ob_action (src, "check_diagram", ""));
  ax = axes ("parent", fig, "position", [0.04 0.08 0.92 0.48], ...
             "xlim", [0 1], "ylim", [0 1], "xtick", [], "ytick", []);
  types = {"Constant", "Time", "Step", "Gain", "Sum", "Product", ...
           "Unit Delay", "Integrator", "Discrete Integrator", "Function", "Scope"};
  button_labels = {"Constant", "Time", "Step", "Gain", "Sum", "Product", ...
                   "Delay", "Integrator", "Discrete Int.", "Function", "Scope"};
  for k = 1:numel (types)
    uicontrol (fig, "style", "pushbutton", "string", button_labels{k}, ...
               "units", "normalized", "position", [0.01+(k-1)*0.09 0.92 0.086 0.06], ...
               "callback", @(src, evt) ob_action (src, "add", types{k}));
  endfor
  labels = {"Connect", "Disconnect", "Edit", "Settings", "Run", ...
            "Save", "Load", "Delete", "Oscillator"};
  actions = {"connect", "disconnect", "edit", "settings", "run", ...
             "save", "load", "delete", "example"};
  for k = 1:numel (labels)
    uicontrol (fig, "style", "pushbutton", "string", labels{k}, ...
               "units", "normalized", "position", [0.01+(k-1)*0.109 0.84 0.105 0.06], ...
               "callback", @(src, evt) ob_action (src, actions{k}, ""));
  endfor
  for k = 1:3
    history_labels = {"New", "Undo", "Redo"};
    history_actions = {"new", "undo", "redo"};
    uicontrol (fig, "style", "pushbutton", "string", history_labels{k}, ...
               "units", "normalized", "position", [0.01+(k-1)*0.109 0.76 0.105 0.06], ...
               "callback", @(src, evt) ob_action (src, history_actions{k}, ""));
  endfor
  uicontrol (fig, "style", "pushbutton", "string", "Library...", ...
             "units", "normalized", "position", [0.556 0.76 0.105 0.06], ...
             "tooltipstring", "Add a library block. Press Ctrl+L to browse by category.", ...
             "callback", @(src, evt) ob_action (src, "library", ""));
  advanced_labels = {"Transport Delay", "Limited Int."};
  advanced_types = {"Transport Delay", "Limited Integrator"};
  for k = 1:numel (advanced_labels)
    uicontrol (fig, "style", "pushbutton", "string", advanced_labels{k}, ...
               "units", "normalized", "position", [0.338+(k-1)*0.109 0.76 0.105 0.06], ...
               "callback", @(src, evt) ob_action (src, "add", advanced_types{k}));
  endfor
  subsystem_labels = {"Subsystem", "Inport", "Outport", "Enter", "Up", "Nested Demo", ...
                      "Export C", "Inputs", "Input Demo"};
  subsystem_actions = {"add", "add", "add", "enter", "up", "example_nested", ...
                       "export_c", "inputs", "example_inputs"};
  subsystem_data = {"Subsystem", "Inport", "Outport", "", "", "", "", "", ""};
  for k = 1:numel (subsystem_labels)
    uicontrol (fig, "style", "pushbutton", "string", subsystem_labels{k}, ...
               "units", "normalized", "position", [0.01+(k-1)*0.109 0.68 0.105 0.06], ...
               "callback", @(src, evt) ob_action (src, subsystem_actions{k}, subsystem_data{k}));
  endfor
  rate_labels = {"Rate Transition", "Sample Time", "Rate Demo", "Saturation", ...
                 "Dead Zone", "Switch", "Control Demo"};
  rate_actions = {"add", "sample_time", "example_multirate", "add", "add", "add", "example_control"};
  rate_data = {"Rate Transition", "", "", "Saturation", "Dead Zone", "Switch", ""};
  for k = 1:numel (rate_labels)
    uicontrol (fig, "style", "pushbutton", "string", rate_labels{k}, ...
               "units", "normalized", "position", [0.01+(k-1)*0.14 0.60 0.136 0.06], ...
               "callback", @(src, evt) ob_action (src, rate_actions{k}, rate_data{k}));
  endfor
  status = uicontrol (fig, "style", "text", "units", "normalized", ...
                      "position", [0.667 0.76 0.323 0.055], ...
                      "horizontalalignment", "left");
  state = struct ("model", initial_model, "selected", 0, ...
                  "mode", "select", "source", 0, "axes", ax, ...
                  "dragging", false, "config", config, "status", status);
  state.undo = {}; state.redo = {};
  state.options = ob_solver_options ();
  if (isfield (initial_model, 'simulink_params') && isstruct (initial_model.simulink_params) ...
      && isscalar (initial_model.simulink_params) && isfield (initial_model.simulink_params, 'NativeSnapshot'))
    original = initial_model.simulink_params.NativeSnapshot;
    state.config = ob_validate_config (original.config);
    state.options = ob_solver_options (original.options);
  endif
  state.path = [];
  state.saved = ob_snapshot (state);
  % guidata writes this property in Octave. Track writes outside the editor
  % separately from its replaceable state; unsupported runtimes fall back to
  % deep scene comparison on every motion.
  setappdata (fig, 'ob_state_guard', false);
  setappdata (fig, 'ob_external_state', true);
  setappdata (fig, 'ob_external_revision', 0);
  listener = false;
  try
    addlistener (fig, '__guidata__', @ob_state_changed);
    listener = true;
  catch
  end_try_catch
  setappdata (fig, 'ob_state_listener', listener);
  ob_store_state (fig, state);
  ob_draw (fig);
endfunction

function ob_close_gpio_panel (fig,evt)
  panel = getappdata (fig,'ob_gpio_panel');
  if (! isempty (panel) && ishghandle (panel)), delete (panel); endif
endfunction

function ob_action (src, action, data)
  fig = ancestor (src, "figure");
  state = guidata (fig);
  before = ob_snapshot (state);
  selection_only = strcmp(action,'select') && strcmp(state.mode,'select');
  diagram = ob_model_at (state.model, state.path);
  gpio = strcmp (action, 'raspi_add');
  if (gpio)
    if (! isempty (state.path))
      errordlg ("GPIO connects to root ports. Return to the top diagram first.");
      return;
    endif
    action = 'add';
  endif
  switch (action)
    case "enter"
      if (state.selected < 1 || ! strcmp (diagram.blocks(state.selected).type, "Subsystem"))
        errordlg ("Select a Subsystem block first."); return;
      endif
      state.path(end + 1) = state.selected;
      state.selected = 0; state.mode = "select"; state.source = 0; state.dragging = false;
    case "up"
      if (isempty (state.path)), return; endif
      selected = state.path(end); state.path(end) = [];
      state.selected = selected; state.mode = "select"; state.source = 0; state.dragging = false;
    case "new"
      if (! ob_discard (state)), return; endif
      state.path = [];
      state.config = [0 10 0.1]; state.options = ob_solver_options ();
      empty_blocks = struct ("type", {}, "value", {}, "name", {}, "x", {}, "y", {});
      state.model = struct ("blocks", empty_blocks, "edges", zeros (0, 2));
      state.selected = 0; state.mode = "select"; state.source = 0;
    case {"undo", "redo"}
      if (isempty (state.(action))), return; endif
      if (strcmp (action, "undo")), other = "redo"; else other = "undo"; endif
      state.(other){end + 1} = before;
      previous = state.(action){end}; state.(action)(end) = [];
      state.model = previous.model; state.config = previous.config;
      state.options = previous.options;
      state.path = [];
      state.selected = 0; state.mode = "select"; state.source = 0;
    case "add"
      block = struct ("type", data, "value", [], "name", data, ...
                      "x", 0.18 + 0.14 * mod (numel (diagram.blocks), 5), ...
                      "y", 0.77 - 0.17 * mod (floor (numel (diagram.blocks) / 5), 5));
      if (strcmp (data, "Subsystem"))
        block.value = ob_subsystem_template ();
      elseif (strcmp (data, "PID Controller"))
        block.value = ob_pid_controller (1, .2, .01, 10);
      elseif (strcmp (data, "Discrete PID"))
        block.value = ob_pid_controller (1, .2, .01, 10, struct ('domain','discrete','Ts',.1));
      elseif (strcmp (data, "Luenberger Observer"))
        block.value = ob_luenberger_observer (-1, 1, 1, 0, 3);
      elseif (strcmp (data, "RC Low Pass"))
        block.value = ob_rc (1, 1);
      elseif (strcmp (data, "Series RLC"))
        block.value = ob_rlc ();
      elseif (strcmp (data, "DC Motor"))
        block.value = ob_dc_motor ();
      elseif (any (strcmp (data, {"Inport", "Outport"})))
        ids = find (strcmp ({diagram.blocks.type}, data));
        block.value = numel (ids) + 1;
        if (gpio && strcmp (data, 'Inport'))
          block.name = sprintf ('Digital input %d', block.value);
          diagram.inputs{block.value} = ob_input_signal (0, 0);
        elseif (gpio)
          block.name = sprintf ('Digital output %d', block.value);
        endif
      endif
      if (isstruct (block.value)), block.type = "Subsystem"; endif
      if (any (strcmp (data, {"Transport Delay", "Limited Integrator"})))
        [block.value, accepted] = ob_advanced_dialog (data, []);
        if (! accepted), return; endif
      elseif (strcmp (data, "Constant") || strcmp (data, "Gain") ...
          || strcmp (data, "Unit Delay") || strcmp (data, "Integrator") ...
          || strcmp (data, "Discrete Integrator") ...
          || strcmp (data, "Rate Transition") ...
          || any (strcmp (data, {"Saturation", "Dead Zone", "Switch"})) ...
          || strcmp (data, "Step"))
        default_text = "1";
        if (strcmp (data, "Unit Delay") || strcmp (data, "Integrator") ...
            || strcmp (data, "Discrete Integrator"))
          default_text = "0";
        elseif (strcmp (data, "Step"))
          default_text = "[1 0 1]";
        endif
        if (strcmp (data, "Rate Transition")), default_text = "0"; endif
        if (any (strcmp (data, {"Saturation", "Dead Zone"}))), default_text = "[-1 1]"; endif
        if (strcmp (data, "Switch")), default_text = "0"; endif
        prompt_text = sprintf ("Octave expression for %s:", data);
        if (any (strcmp (data, {"Saturation", "Dead Zone", "Switch"})))
          prompt_text = ob_control_prompt (data);
        endif
        prompt = {prompt_text};
        defaults = {default_text};
        answer = inputdlg (prompt, "Block Value", 1, defaults);
        if (isempty (answer)), return; endif
        try
          block.value = evalin ("base", answer{1});
          ob_validate_control_parameter (data, block.value);
        catch err
          errordlg (err.message, "Invalid Octave Expression"); return;
        end_try_catch
      elseif (any (strcmp (data, {"Goto", "From"})))
        answer = inputdlg ({"Local tag name:"}, sprintf ("%s Tag", data), 1, {"A"});
        if (isempty (answer)), return; endif
        tag = strtrim (answer{1});
        if (isempty (tag)), errordlg ("Enter a nonempty tag name."); return; endif
        block.value = tag;
      elseif (strcmp (data, "Function"))
        answer = inputdlg ({"Octave function name on the path:", "Number of outputs (positive integer):"}, ...
                           "Function Block", 1, {"sin", "1"});
        if (isempty (answer)), return; endif
        block.name = strtrim (answer{1});
        if (! isvarname (block.name))
          errordlg ("Enter a valid function name."); return;
        endif
        try
          block.outputs = str2double (answer{2});
          block.outputs = ob_function_output_count (block);
        catch err
          errordlg (err.message, "Invalid Function Settings"); return;
        end_try_catch
      endif
      diagram.blocks = ob_store_block (diagram.blocks, numel(diagram.blocks) + 1, block);
      if (strcmp (data, 'Outport') && isfield (diagram, 'execution') ...
          && isfield (diagram.execution, 'initial_outputs') && iscell (diagram.execution.initial_outputs))
        diagram.execution.initial_outputs{end + 1} = 0;
        % A per-port OutputWhenDisabled list grows with the Outports (as in
        % ob_simulink), or the subsystem would no longer validate.
        if (isfield (diagram.execution, 'outputs') && iscell (diagram.execution.outputs))
          diagram.execution.outputs{end + 1} = 'held';
        endif
      endif
      if (isfield (diagram, "sample_times")), diagram.sample_times(end + 1, :) = [0 0]; endif
      state.selected = numel (diagram.blocks);
    case "library"
      % A block from the add_block library, built by ob_simulink itself.
      [block, rate, accepted] = ob_library_dialog (diagram, strcmp (data, 'categories'));
      if (! accepted), return; endif
      if (ischar (block))
        % Diagram ports need the native numbering and subsystem updates.
        ob_action (src, "add", block);
        return;
      endif
      block.x = 0.18 + 0.14 * mod (numel (diagram.blocks), 5);
      block.y = 0.77 - 0.17 * mod (floor (numel (diagram.blocks) / 5), 5);
      diagram.blocks = ob_store_block (diagram.blocks, numel (diagram.blocks) + 1, block);
      if (any (rate) && ! isfield (diagram, "sample_times"))
        diagram.sample_times = zeros (numel (diagram.blocks) - 1, 2);
      endif
      if (isfield (diagram, "sample_times")), diagram.sample_times(end + 1, :) = rate; endif
      state.selected = numel (diagram.blocks);
    case "select"
      if (! strcmp (state.mode, "select"))
        if (state.source == 0)
          state.source = data;
        else
          try
            ports = ob_choose_ports (diagram, state.source, data, state.mode);
            if (! isempty (ports))
              if (strcmp (state.mode, "connect"))
                diagram = ob_connect (diagram, state.source, data, ports(1), ports(2));
              else
                diagram = ob_disconnect (diagram, state.source, data, ports(1), ports(2));
              endif
            endif
          catch err
            errordlg (err.message, "Connection Error");
          end_try_catch
          state.mode = "select";
          state.source = 0;
        endif
      else
        state.dragging = true;
        state.drag_moved = false;
        state.drag_before = before;
        state.drag_target = struct ('id',data,'path',state.path);
        point = get (state.axes, "currentpoint");
        state.drag_origin = point(1, 1:2);
        state.drag_position = [diagram.blocks(data).x, diagram.blocks(data).y];
      endif
      state.selected = data;
    case "connect"
      state.mode = "connect";
      state.source = 0;
      disp ("Octave Blocks: click source, then destination.");
    case "disconnect"
      state.mode = "disconnect";
      state.source = 0;
      disp ("Octave Blocks: click source, then destination to disconnect.");
    case "edit"
      id = state.selected;
      if (isempty (id) || ! isscalar (id) || id < 1 ...
          || id > numel (diagram.blocks))
        return;
      endif
      block = diagram.blocks(id);
      if (strcmp (block.type, "Subsystem"))
        try
          [candidate, accepted] = ob_edit_subsystem (block);
          if (! accepted), return; endif
          diagram.edges = ob_remap_controls (ob_edges (diagram), id, block, candidate);
          if (strcmp (ob_subsystem_mode (candidate), 'virtual') && isfield (diagram, "sample_times"))
            diagram.sample_times(id, :) = [0 0];
          endif
          execution = ob_execution_options (candidate.value,false);
          if (strcmp(execution.control,'continuous') && isfield(diagram,'sample_times'))
            diagram.sample_times(id,:) = [0 0];
          endif
          diagram.blocks(id) = candidate;
        catch err
          errordlg (err.message, "Invalid Subsystem Settings"); return;
        end_try_catch
      elseif (strcmp (block.type, "Function"))
        old_count = ob_function_output_count (block);
        count_text = num2str (old_count);
        answer = inputdlg ({"Octave function name:", "Number of outputs (positive integer):"}, "Edit Function", 1, ...
                           {block.name, count_text});
        if (isempty (answer)), return; endif
        name = strtrim (answer{1});
        if (! isvarname (name)), errordlg ("Enter a valid function name."); return; endif
        try
          candidate = block;
          candidate.name = name; candidate.outputs = str2double (answer{2});
          candidate.outputs = ob_function_output_count (candidate);
          if (candidate.outputs < old_count)
            wires = ob_edges (diagram);
            wires(wires(:, 1) == id & wires(:, 2) > candidate.outputs, :) = [];
            diagram.edges = wires;
          endif
          diagram.blocks = ob_store_block (diagram.blocks, id, candidate);
        catch err
          errordlg (err.message, "Invalid Function Settings"); return;
        end_try_catch
      elseif (any (strcmp (block.type, {"Transport Delay", "Limited Integrator"})))
        [value, accepted] = ob_advanced_dialog (block.type, block.value);
        if (! accepted), return; endif
        candidate = block; candidate.value = value;
        % Turning a reset off removes the wire to the reset port.
        port_count = ob_block_ports (candidate);
        wires = ob_edges (diagram);
        if (any (wires(:, 3) == id & wires(:, 4) > port_count))
          wires(wires(:, 3) == id & wires(:, 4) > port_count, :) = [];
          diagram.edges = wires;
        endif
        diagram.blocks = ob_store_block (diagram.blocks, id, candidate);
      elseif (any (strcmp (block.type, {"Constant", "Gain", "Step", ...
                                     "Unit Delay", "Integrator", ...
                                     "Discrete Integrator", "Rate Transition", "Inport", "Outport", ...
                                     "Saturation", "Dead Zone", "Switch"})))
        current_value = block.value;
        prompt = {"Octave expression:"};
        if (any (strcmp (block.type, {"Saturation", "Dead Zone", "Switch"})))
          prompt_text = ob_control_prompt (block.type);
          prompt = {prompt_text};
        endif
        value_text = ob_value_text (current_value);
        defaults = {value_text};
        answer = inputdlg (prompt, "Edit Block Value", 1, defaults);
        if (isempty (answer)), return; endif
        try
          candidate_value = evalin ("base", answer{1});
          ob_validate_control_parameter (block.type, candidate_value);
          diagram.blocks(id).value = candidate_value;
          if (any (strcmp (block.type, {'Inport', 'Outport'})))
            diagram = ob_renumber_ports (diagram, id, current_value);
          endif
        catch err
          errordlg (err.message, "Invalid Octave Expression"); return;
        end_try_catch
      elseif (any (strcmp (block.type, {"Goto", "From"})))
        cur = block.value;
        if (! ischar (cur)), cur = "A"; endif
        answer = inputdlg ({"Local tag name:"}, sprintf ("Edit %s Tag", block.type), 1, {cur});
        if (isempty (answer)), return; endif
        tag = strtrim (answer{1});
        if (isempty (tag)), errordlg ("Enter a nonempty tag name."); return; endif
        diagram.blocks(id).value = tag;
      endif
    case "settings"
      answer = inputdlg ({"Start time", "Stop time", "Output interval / RK4 step", ...
                         "Solver: rk4, ode45, or ode15s", "Relative tolerance", ...
                         "Absolute tolerance", "Maximum internal step (Inf = no extra limit)", ...
                         "Locate zero crossings (0 or 1)"}, ...
                         "Simulation Settings", 1, ...
                         {num2str(state.config(1), 17), num2str(state.config(2), 17), ...
                          num2str(state.config(3), 17), state.options.solver, ...
                          num2str(state.options.reltol, 17), num2str(state.options.abstol, 17), ...
                          num2str(state.options.maxstep, 17), num2str(state.options.zero_crossings, 17)});
      if (isempty (answer)), return; endif
      try
        config = ob_validate_config (cellfun (@str2double, answer(1:3)));
        options = state.options;
        options.solver = strtrim (answer{4});
        options.reltol = str2double (answer{5});
        options.abstol = str2double (answer{6});
        options.maxstep = str2double (answer{7});
        options.zero_crossings = str2double (answer{8});
        options = ob_solver_options (options);
      catch err
        errordlg (err.message, "Invalid Simulation Settings"); return;
      end_try_catch
      state.config = config; state.options = options;
    case "sample_time"
      id = state.selected;
      if (id < 1 || ! ob_has_sample_time (diagram.blocks(id)))
        errordlg ("Select a Unit Delay, Discrete Integrator, Rate Transition, or conditional subsystem first."); return;
      endif
      rates = ob_sample_times (diagram);
      answer = inputdlg ({"Period (0 = output schedule)", "Offset from simulation start"}, ...
                         "Block Sample Time", 1, {num2str(rates(id, 1),17), num2str(rates(id, 2),17)});
      if (isempty (answer)), return; endif
      candidate = diagram;
      rates(id, :) = cellfun (@str2double, answer(:))';
      candidate.sample_times = rates;
      try
        candidate.sample_times = ob_sample_times (candidate);
      catch err
        errordlg (err.message, "Invalid Sample Time"); return;
      end_try_catch
      diagram = candidate;
    case "inputs"
      [signals, accepted] = ob_edit_root_inputs (state.model);
      if (! accepted), return; endif
      state.model.inputs = signals;
    case "check_diagram"
      try
        selected = [];
        if (state.selected > 0), selected = [state.path state.selected]; endif
        [unused, dims, inputs] = ob_check_diagram (state.model, selected);
        message = "Fixed dimensions agree and no direct loops were found.";
        if (! isempty (dims) || ! isempty (inputs))
          message = [message sprintf("\n%s", diagram.blocks(state.selected).name)];
          for port = 1:rows (inputs)
            message = [message sprintf("\nInput %d   %d x %d", port, inputs(port,:))];
          endfor
          for port = 1:rows (dims)
            message = [message sprintf("\nOutput %d   %d x %d", port, dims(port,:))];
          endfor
        endif
        msgbox (message, "Diagram check");
      catch err
        errordlg (err.message, "Diagram check");
      end_try_catch
      return;
    case {"example", "example_nested", "example_inputs", "example_multirate", ...
          "example_control", "example_hybrid", "example_observer", "example_raspi"}
      if (! ob_discard (state)), return; endif
      state.config = [0 10 0.1]; state.options = ob_solver_options ();
      if (strcmp (action, "example_nested"))
        state.model = ob_subsystem_example ();
      elseif (strcmp (action, "example_raspi"))
        state.model = ob_raspi_example ();
        state.config = [0 1 .25];
      elseif (strcmp (action, "example_inputs"))
        state.model = ob_input_example ();
        state.config = [0 1 0.1];
      elseif (strcmp (action, "example_multirate"))
        state.model = ob_multirate_example ();
        state.config = [0 1 0.1];
      elseif (strcmp (action, "example_control"))
        state.model = ob_control_example ();
        state.config = [0 4 0.1];
      elseif (strcmp (action, "example_observer"))
        state.model = ob_observer_feedback_example ();
        state.config = [0 8 .05];
      elseif (strcmp (action, "example_hybrid"))
        pid = ob_pid_controller (1, .2, .01, 10, struct ('domain','discrete','Ts',.1));
        state.model = ob_hybrid_loop (ob_rc (1, 1), pid, [.05 0; .2 .05]);
        state.config = [0 4 .05];
      else
        state.model = ob_oscillator ();
      endif
      state.path = [];
      state.selected = 0;
      state.mode = "select";
      state.source = 0;
    case "delete"
      id = state.selected;
      if (id < 1), return; endif
      deleted = diagram.blocks(id);
      edges = ob_edges (diagram);
      rates = ob_sample_times (diagram);
      diagram.blocks(id) = [];
      if (any (strcmp (deleted.type, {'Inport', 'Outport'})))
        diagram = ob_remove_port (diagram, deleted);
        if (! isempty (state.path))
          kind = 'input';
          if (strcmp (deleted.type, 'Outport')), kind = 'output'; endif
          state.model = ob_drop_parent_ports (state.model, state.path, kind, deleted.value, deleted.value);
        endif
      endif
      if (isfield (diagram, "sample_times"))
        rates(id, :) = []; diagram.sample_times = rates;
      endif
      edges(any (edges(:, [1 3]) == id, 2), :) = [];
      indices = edges(:, [1 3]);
      indices(indices > id) -= 1;
      edges(:, [1 3]) = indices;
      diagram.edges = edges;
      state.selected = 0;
    case "run"
      try
        scopes = ob_scope_paths (state.model);
        if (isempty (scopes) && isfield (state.model, 'control_labels'))
          % Imported systems already expose their output through Outport.
          scopes = num2cell (find (strcmp ({state.model.blocks.type}, 'Outport')));
        endif
        if (isempty (scopes))
          errordlg ("Add and connect a Scope block first."); return;
        endif
        t = ob_time_grid (state.config(1), state.config(2), state.config(3));
        % Scalar Outport initial outputs take their port's width from the
        % start (Simulink), so every Scope trace has one sample shape.
        result = ob_run (ob_expand_initial_outputs (state.model), t, state.options);
        scope_traces = cell (1, numel (scopes));
        for k = 1:numel (scopes)
          try
            scope_traces{k} = ob_scope_data (result, scopes{k});
          catch err
            if (isempty (strfind (err.message, 'conditional child has not executed'))), rethrow (err); endif
          end_try_catch
        endfor
        available = ! cellfun (@isempty, scope_traces);
        if (! any (available))
          assignin ('base', 'ob_last_result', result);
          msgbox (["None of the conditional subsystems containing a Scope block executed during this run. " ...
                   "Enable or trigger a subsystem, then run again."], "No Scope Samples");
          return;
        endif
        figure ("name", "Octave Blocks scopes", "numbertitle", "off");
        hold on;
        for k = find (available)
          path = scopes{k};
          traces = scope_traces{k};
          path_text = sprintf ("%d/", path); path_text(end) = [];
          handles = plot (result.t, traces);
          for channel = 1:columns (traces)
            if (columns (traces) == 1)
              label = sprintf ("Scope %s", path_text);
            else
              label = sprintf ("Scope %s [%d]", path_text, channel);
            endif
            set (handles(channel), "displayname", label);
          endfor
        endfor
        xlabel ("Time"); ylabel ("Value"); grid on; legend show;
        assignin ("base", "ob_last_result", result);
      catch err
        errordlg (err.message, "Simulation Error");
      end_try_catch
    case "export_c"
      [file, folder] = uiputfile ("*.c", "Export standalone C model");
      if (! isequal (file, 0))
        try
          info = ob_codegen (state.model, fullfile(folder, file), state.config, state.options);
          assignin ("base", "ob_last_export", info);
          msgbox (sprintf("C source exported to:\n%s\n\nSee CODEGEN.md for build and API instructions.", ...
                           fullfile(folder, file)), "C export complete");
        catch err
          errordlg (err.message, "C Export Error"); return;
        end_try_catch
      endif
    case "save"
      [file, folder] = uiputfile ("*.mat", "Save Octave Blocks model");
      if (! isequal (file, 0))
        try
          ob_save_model (fullfile (folder, file), state.model, state.config, state.options);
          state.saved = ob_snapshot (state);
        catch err
          errordlg (err.message, "Save Error"); return;
        end_try_catch
      endif
    case "load"
      if (! ob_discard (state)), return; endif
      [file, folder] = uigetfile ("*.mat", "Load Octave Blocks model");
      if (! isequal (file, 0))
        try
          [model, config, options] = ob_load_model (fullfile (folder, file));
        catch err
          errordlg (err.message, "Load Error"); return;
        end_try_catch
        state.model = model; state.config = config; state.options = options;
        state.path = [];
        state.selected = 0;
        state.mode = "select";
        state.source = 0;
        state.saved = ob_snapshot (state);
      endif
  endswitch
  if (! selection_only && any (strcmp (action, {"add", "library", "select", "edit", "delete", "sample_time"})))
    if (! isempty (state.path) && any (strcmp (action, {'add', 'library'})) ...
        && strcmp (diagram.blocks(end).type, 'Inport'))
      parent = ob_model_at (state.model, state.path(1:end-1));
      id = state.path(end);
      old = parent.blocks(id); candidate = old; candidate.value = diagram;
      parent.edges = ob_remap_controls (ob_edges (parent), id, old, candidate);
      state.model = ob_set_model_at (state.model, state.path(1:end-1), parent);
    endif
    state.model = ob_set_model_at (state.model, state.path, diagram);
  endif
  if (! selection_only && ! any (strcmp (action, {"undo", "redo"})) ...
      && ! isequal (before, ob_snapshot (state)))
    state = ob_record (state, before);
  endif
  ob_store_state (fig, state);
  ob_draw (fig, false, selection_only);
endfunction

function ob_view (fig, evt)
  state = guidata (fig);
  if (isempty (state) || state.dragging), return; endif
  ax = state.axes;
  origin = [get(ax,'xlim')(1) get(ax,'ylim')(1)];
  span = [diff(get(ax,'xlim')) diff(get(ax,'ylim'))];
  if (isfield (evt, 'VerticalScrollCount'))
    point = get (ax, 'currentpoint')(1,1:2);
    if (any (! isfinite (point) | point < origin | point > origin + span)), return; endif
    next = max (1/16, min (1, span * 1.2^evt.VerticalScrollCount));
    origin = point - (point-origin) .* next ./ span;
    span = next;
  elseif (isfield (evt, 'Key'))
    switch (evt.Key)
      case 'l'
        if (any (strcmp (evt.Modifier, 'control'))), ob_action (fig, 'library', 'categories'); endif
        return;
      case 'home', origin = [0 0]; span = [1 1];
      case 'leftarrow', origin(1) -= span(1)/5;
      case 'rightarrow', origin(1) += span(1)/5;
      case 'downarrow', origin(2) -= span(2)/5;
      case 'uparrow', origin(2) += span(2)/5;
      otherwise, return;
    endswitch
  else
    return;
  endif
  origin = max (0, min (1-span, origin));
  set (ax, 'xlim', origin(1)+[0 span(1)], 'ylim', origin(2)+[0 span(2)]);
endfunction

function ob_drag (fig)
  state = get (fig, '__guidata__');
  if (! state.dragging), return; endif
  % A programmatic selection/navigation change must not reuse an old anchor.
  diagram = ob_model_at (state.model, state.path);
  if (state.selected < 1 || state.selected > numel(diagram.blocks) ...
      || ! isfield(state,'drag_target') ...
      || state.drag_target.id != state.selected ...
      || ! isequal(state.drag_target.path,state.path))
    if (isfield(state,'drag_moved') && state.drag_moved ...
        && ! isequal(state.drag_before,ob_snapshot(state)))
      state = ob_record (state, state.drag_before);
    endif
    state.dragging = false;
    if (state.selected > numel(diagram.blocks)), state.selected = 0; endif
    ob_store_state (fig, state); ob_draw (fig); return;
  endif
  point = get (state.axes, "currentpoint");
  shift = point(1, 1:2) - state.drag_origin;
  if (norm (shift) < 0.002), return; endif
  position = state.drag_position + shift;
  position = [max(0.11,min(0.89,position(1))) max(0.06,min(0.94,position(2)))];
  previous_position = [diagram.blocks(state.selected).x diagram.blocks(state.selected).y];
  if (all (position == previous_position)), return; endif
  diagram.blocks(state.selected).x = position(1);
  diagram.blocks(state.selected).y = position(2);
  state.drag_moved = true;
  state.model = ob_set_model_at (state.model, state.path, diagram);
  % Publish the model and its updated scene together, once per motion.
  ob_draw (fig, true, false, struct('id',state.selected,'position',previous_position), state);
endfunction

function ob_stop_drag (fig)
  ob_drag (fig);
  state = guidata (fig);
  if (! state.dragging), return; endif
  moved = isfield(state,'drag_moved') && state.drag_moved;
  if (moved && isfield (state, "drag_before") ...
      && ! isequal (state.drag_before, ob_snapshot (state)))
    state = ob_record (state, state.drag_before);
  endif
  state.dragging = false;
  ob_store_state (fig, state);
  if (moved), ob_draw (fig); endif
endfunction

function ob_draw (fig, geometry_only = false, selection_only = false, motion = [], state = [])
  if (isempty (state)), state = guidata (fig); endif
  provenance = get(fig,'__appdata__');
  revision = provenance.ob_external_revision;
  trusted_state = provenance.ob_state_listener && ! provenance.ob_external_state;
  ax = state.axes;
  diagram = ob_model_at (state.model, state.path);
  % A selection changes neither snapshot. The listener detects external
  % guidata writes. Without that guarantee compare the snapshots directly.
  key = struct('current',ob_snapshot(state),'saved',state.saved);
  cached_selection = selection_only && isfield(state,'graphics') ...
      && all(isfield(state.graphics,{'draw_key','dirty'})) ...
      && (trusted_state || isequal(state.graphics.draw_key,key));
  if (cached_selection), dirty = state.graphics.dirty;
  else
    dirty = false;
    if (geometry_only)
      % Different saved coordinates already prove that the snapshots differ.
      % Fall back to full equality when an external save matches this motion.
      try
        saved_diagram = ob_model_at (state.saved.model, state.path);
        id = state.selected;
        dirty = ! isequal([saved_diagram.blocks(id).x saved_diagram.blocks(id).y], ...
                         [diagram.blocks(id).x diagram.blocks(id).y]);
      catch
      end_try_catch
    endif
    if (! dirty), dirty = ! isequal(state.saved,key.current); endif
  endif
  title_text = "Octave Blocks";
  if (dirty), title_text = [title_text " *"]; endif
  if (! strcmp (get (fig, 'name'), title_text)), set (fig, "name", title_text); endif
  % Rates belong to a single diagram. Reuse only on verified selections.
  rates = [];
  if (cached_selection && isfield (state.graphics, 'rates') && isequal (state.graphics.path, state.path))
    rates = state.graphics.rates;
  endif
  % Position is absent from the status text. Avoid revalidating the
  % diagram's sample times on every motion of a sampled block.
  if (! (geometry_only && trusted_state && ! isempty (motion) ...
         && isfield (state, 'graphics') && isfield (state.graphics, 'selected') ...
         && state.graphics.selected == state.selected))
    [status_text, rates] = ob_status_text (state, diagram, rates);
    set (state.status, "string", status_text);
  endif
  if (isfield(state,'graphics'))
    cache = state.graphics;
    valid = all(isfield(cache,{'incident','path','blocks','handles','diagram','selected', ...
                              'bodies','edges','wires','inputs','outputs','routes','settled','deferred'})) ...
            && numel(cache.incident)==numel(diagram.blocks) ...
            && isequal(cache.path,state.path) && numel(cache.blocks)==numel(diagram.blocks) ...
            && all(isgraphics(cache.handles));
    moved = [];
    if (valid && geometry_only)
      % Reconstruct the scene immediately before ob_drag's single mutation.
      % Full equality detects external edits, including other coordinates; the
      % private motion hint alone is never evidence that the cache is current.
      provenance = get(fig,'__appdata__');
      coherent_motion = ! isempty(motion) && provenance.ob_state_listener ...
                         && ! provenance.ob_external_state;
      if (! coherent_motion && ! isempty(motion))
        coherent_motion = ob_motion_coherent(cache.diagram,diagram,motion);
      endif
      if (coherent_motion)
        moved = motion.id;
      else
        % External multi-block moves can still retain their graphics. Changes
        % to ports, attributes or edges require a complete scene rebuild.
        current_scene = diagram; previous_scene = cache.diagram;
        current_scene.blocks = rmfield(current_scene.blocks,{'x','y'});
        previous_scene.blocks = rmfield(previous_scene.blocks,{'x','y'});
        valid = isequal(current_scene,previous_scene);
        if (valid), moved = ob_moved_blocks(cache.diagram,diagram); endif
      endif
    endif
    if (valid && (geometry_only || cached_selection || isequal(cache.diagram,diagram)))
      if (geometry_only)
        for id = reshape(moved,1,[])
          delta = [diagram.blocks(id).x-cache.diagram.blocks(id).x ...
                   diagram.blocks(id).y-cache.diagram.blocks(id).y];
          if (any(delta != 0))
            % Port marker/label pairs sit between the body and its label.
            objects = cache.blocks{id};
            shapes = objects([1 2:2:end-1]);
            % Text layout dominates motion on Qt. Keep the title live and
            % lay out the small port numbers once when the drag settles.
            if (! cache.deferred(id) && numel (objects) > 2)
              set (objects(3:2:end-1), 'visible', 'off');
              cache.deferred(id) = true;
            endif
            set (objects(end), 'position', [diagram.blocks(id).x diagram.blocks(id).y 0]);
            props = {'xdata', 'ydata'};
            for axis_id = find (delta != 0)
              prop = props(axis_id);
              coords = get (shapes(:), prop);
              for k = 1:numel (shapes)
                coords{k} += delta(axis_id);
              endfor
              set (shapes(:), prop, coords);
            endfor
          endif
        endfor
        % While a block moves, only its own wires are rerouted, around the
        % unchanged routes of the others. The drop routes everything again.
        if (! isempty(moved))
          if (isscalar (moved)), incident = cache.incident{moved};
          else incident = unique([cache.incident{moved}]); endif
          if (coherent_motion && ! cache.settled)
            motion.delta = delta;
            routes = ob_route_wires ([], cache.edges, [], [], cache.routes, incident, motion);
          else
            routes = ob_route_wires (block_centers (diagram), cache.edges, cache.inputs, ...
                                     cache.outputs, cache.routes, incident);
          endif
          cache = update_routes(cache,routes,incident);
          cache.settled = false;
        endif
      elseif (! cache.settled)
        for id = find (cache.deferred)
          objects = cache.blocks{id};
          for k = 1:(cache.inputs(id) + cache.outputs(id))
            marker = objects(2*k);
            side = 2 * (k > cache.inputs(id)) - 1;
            pos = [get(marker,'xdata') + side * .012, get(marker,'ydata'), 0];
            set (objects(2*k+1), 'position', pos, 'visible', 'on');
          endfor
        endfor
        cache.deferred(:) = false;
        routes = ob_route_wires(block_centers(diagram),cache.edges,cache.inputs,cache.outputs);
        cache = update_routes(cache,routes,1:rows(cache.edges));
        cache.settled = true;
      endif
      if (cache.selected != state.selected)
        if (cache.selected > 0), set(cache.bodies(cache.selected),'facecolor',[.86 .91 .99]); endif
        if (state.selected > 0), set(cache.bodies(state.selected),'facecolor',[1 .83 .50]); endif
      endif
      cache.diagram = diagram; cache.selected = state.selected;
      cache.draw_key = key; cache.dirty = dirty;
      cache.rates = rates;
      state.graphics = cache; ob_store_state(fig,state);
      ob_scene_verified(fig,revision);
      ob_flush_canvas (fig);
      return;
    endif
  endif
  limits = get (ax, {'xlim', 'ylim'});
  if (isfield (state, 'graphics') && ! isequal (state.graphics.path, state.path))
    limits = {[0 1], [0 1]};
  endif
  cla (ax);
  hold (ax, "on");
  xlim (ax, limits{1}); ylim (ax, limits{2});
  set (ax, "xtick", [], "ytick", [], "box", "on", ...
       "zlimmode", "manual", "climmode", "manual", "alimmode", "manual");
  edges = ob_edges (diagram);
  cache = struct ('path',state.path,'diagram',diagram,'selected',state.selected, ...
                  'blocks',{cell(1,numel(diagram.blocks))},'bodies',zeros(1,numel(diagram.blocks)), ...
                  'wires',zeros(rows(edges),2),'edges',edges,'handles',[], ...
                  'incident',{cell(1,numel(diagram.blocks))},'draw_key',key,'dirty',dirty, ...
                  'inputs',zeros(1,numel(diagram.blocks)),'outputs',zeros(1,numel(diagram.blocks)), ...
                  'routes',{cell(rows(edges),1)},'settled',true, ...
                  'deferred',false(1,numel(diagram.blocks)));
  for id = 1:numel(diagram.blocks)
    [inputs,outputs] = ob_block_ports(diagram.blocks(id));
    if (isinf(inputs)), inputs = max(1,max([0;edges(edges(:,3)==id,4)])); endif
    cache.inputs(id) = inputs; cache.outputs(id) = outputs;
  endfor
  % Wires are routed together so that different signals never share a
  % segment. Routes are display data only; the model stores no geometry.
  cache.routes = ob_route_wires (block_centers(diagram), edges, cache.inputs, cache.outputs);
  for k = 1:rows (edges)
    edge = edges(k, :);
    cache.incident{edge(1)}(end+1) = k;
    if (edge(3)!=edge(1)), cache.incident{edge(3)}(end+1) = k; endif
    cache.wires(k,:) = draw_signal (ax, cache.routes{k});
  endfor
  for id = 1:numel (diagram.blocks)
    block = diagram.blocks(id);
    face = [0.86 0.91 0.99];
    if (state.selected == id), face = [1 0.83 0.50]; endif
    xx = block.x + [-0.105 0.105 0.105 -0.105];
    yy = block.y + [-0.052 -0.052 0.052 0.052];
    body = patch ("parent", ax, "xdata", xx, "ydata", yy, ...
           "facecolor", face, "edgecolor", [0.2 0.3 0.5]);
    label = block.type;
    if (any (strcmp (block.type, {"Function", "Subsystem"}))), label = block.name; endif
    if (strcmp (block.type, "Function"))
      count = ob_function_output_count (block);
      if (count > 1), label = sprintf ("%s\n[%d outputs]", block.name, count); endif
    endif
    if (strcmp (block.type, "Subsystem"))
      mode = ob_subsystem_mode (block);
      if (strcmp (mode, "virtual"))
        label = sprintf ("%s\n[%s]", block.name, mode);
      else
        control_port = 1 + sum (strcmp ({block.value.blocks.type}, "Inport"));
        if (ob_is_combined_mode (mode))
          label = sprintf ("%s\n[%s; enable=%d, trigger=%d]", block.name, mode, control_port, control_port+1);
        elseif (ob_is_resettable_mode (mode))
          label = sprintf ("%s\n[%s; reset=%d]", block.name, mode, control_port);
        else
          label = sprintf ("%s\n[%s; control=%d]", block.name, mode, control_port);
        endif
      endif
    endif
    if (any (strcmp (block.type, {"Inport", "Outport"})))
      label = sprintf ("%s %d", block.type, block.value);
    elseif (any (strcmp (block.type, {"Goto", "From"})))
      tag_text = block.value;
      if (! ischar (tag_text)), tag_text = "?"; endif
      label = sprintf ("%s\n[%s]", block.type, tag_text);
    endif
    cache.bodies(id) = body; objects = body;
    inputs = cache.inputs(id); outputs = cache.outputs(id);
    for port = 1:inputs
      objects = [objects draw_port(ax,block.x-.105,block.y+port_offset(port,inputs),port,-1)];
    endfor
    for port = 1:outputs
      objects = [objects draw_port(ax,block.x+.105,block.y+port_offset(port,outputs),port,1)];
    endfor
    label_object = text (block.x, block.y, label, "parent", ax, ...
          "horizontalalignment", "center", "fontsize", 10);
    cache.blocks{id} = [objects label_object];
    % A block includes its label, port markers, and port numbers. Give every
    % visible part the same owner/callback instead of relying on click-through
    % from a non-hittable child to another object behind it.
    for object = cache.blocks{id}
      setappdata (object, 'ob_block_id', id);
      set (object, 'buttondownfcn', @ob_select_block, ...
                   'hittest', 'on', 'pickableparts', 'all');
    endfor
  endfor
  % Show connected local Goto -> From endpoints with dashed tag links.
  tag_links = [];
  if (! isempty (diagram.blocks))
    btypes = {diagram.blocks.type};
    g_ids = find (strcmp (btypes, "Goto"));
    f_ids = find (strcmp (btypes, "From"));
    for gi = g_ids
      gtag = diagram.blocks(gi).value;
      if (! ischar (gtag)), continue; endif
      for fi = f_ids
        if (ischar (diagram.blocks(fi).value) && strcmp (diagram.blocks(fi).value, gtag))
          gb = diagram.blocks(gi); fb = diagram.blocks(fi);
          tag_links(end + 1) = line ([gb.x fb.x], [gb.y fb.y], "parent", ax, ...
                                     "linestyle", "--", "color", [0.45 0.55 0.72], ...
                                     "linewidth", 1.0, "hittest", "off");
        endif
      endfor
    endfor
  endif
  hold (ax, "off");
  cache.rates = rates;
  cache.handles = [cache.wires(:)' tag_links cache.blocks{:}];
  state.graphics = cache; ob_store_state(fig,state);
  ob_scene_verified(fig,revision);
  ob_flush_canvas (fig);
endfunction

function [status_text, rates] = ob_status_text (state, diagram, rates)
  status_text = sprintf ("%d blocks / %d connections / %s / %s", ...
                         numel (diagram.blocks), rows (diagram.edges), ...
                         state.mode, state.options.solver);
  if (state.selected > 0)
    block = diagram.blocks(state.selected);
    status_text = [status_text " / " block.type];
    if (any (strcmp (block.type, {"Transport Delay", "Limited Integrator"})))
      status_text = [status_text " / " ob_advanced_summary(block)];
    elseif (! isempty (block.value) && ! isstruct (block.value))
      status_text = [status_text " = " ob_value_text(block.value)];
    endif
    if (strcmp (block.type, "Subsystem"))
      mode = ob_subsystem_mode (block);
      status_text = [status_text " / " mode];
      if (! strcmp (mode, "virtual"))
        control_port = 1 + sum (strcmp ({block.value.blocks.type}, "Inport"));
        if (ob_is_combined_mode (mode))
          status_text = [status_text sprintf(" (enable %d, trigger %d)", control_port, control_port+1)];
        elseif (ob_is_resettable_mode (mode))
          status_text = [status_text sprintf(" (reset input %d)", control_port)];
        else
          status_text = [status_text sprintf(" (control input %d)", control_port)];
        endif
      endif
    endif
    if (ob_has_sample_time (block))
      if (isempty (rates)), rates = ob_sample_times (diagram); endif
      status_text = [status_text sprintf(" / Ts=%.6g offset=%.6g", rates(state.selected, :))];
    endif
  endif
  breadcrumb = "root";
  if (! isempty (state.path)), breadcrumb = [breadcrumb sprintf("/%d", state.path)]; endif
  status_text = [breadcrumb " : " status_text];
endfunction

function ob_flush_canvas (fig)
  % Octave's Qt GUI applies axes property changes made inside a callback only
  % at the next graphics flush. A click changes just a patch color, and
  % nothing else would trigger that flush, so the selection highlight stayed
  % stale until some unrelated event. Flush once the editor state is stored,
  % so any callback that runs during the flush sees consistent state.
  if (isgraphics (fig)), drawnow (); endif
endfunction

function coherent = ob_motion_coherent (cached, diagram, motion)
  before_motion = diagram;
  before_motion.blocks(motion.id).x = motion.position(1);
  before_motion.blocks(motion.id).y = motion.position(2);
  coherent = isequal(cached,before_motion);
endfunction

function ob_store_state (fig, state)
  data = get(fig,'__appdata__'); previous = data.ob_state_guard;
  data.ob_state_guard = true; set(fig,'__appdata__',data);
  unwind_protect
    set (fig, '__guidata__', state);
  unwind_protect_cleanup
    if (isgraphics(fig))
      data = get(fig,'__appdata__');
      if (data.ob_state_guard != previous)
        data.ob_state_guard = previous;
        set(fig,'__appdata__',data);
      endif
    endif
  end_unwind_protect
endfunction

function ob_state_changed (fig, evt)
  data = get(fig,'__appdata__');
  if (data.ob_state_guard)
    % Consume this write's token before other listeners run. A listener that
    % writes guidata recursively is an external mutation and invalidates us.
    data.ob_state_guard = false;
  else
    data.ob_external_state = true;
    data.ob_external_revision += 1;
  endif
  set(fig,'__appdata__',data);
endfunction

function ob_scene_verified (fig, revision)
  if (isgraphics(fig))
    data = get(fig,'__appdata__');
    if (data.ob_external_state && data.ob_external_revision==revision)
      data.ob_external_state = false; set(fig,'__appdata__',data);
    endif
  endif
endfunction

function moved = ob_moved_blocks (before, after)
  % Only used when external edits prevent trusting the single-block hint.
  % Compare all x and y coordinates in one vectorized operation using native
  % struct-array field extraction instead of a scalar loop.
  bx = [before.blocks.x]; by = [before.blocks.y];
  ax = [after.blocks.x];  ay = [after.blocks.y];
  moved = find (bx != ax | by != ay);
endfunction

function ob_select_block (src, evt)
  ob_action (src, 'select', getappdata(src,'ob_block_id'));
endfunction

function ob_pointer_select (fig, evt)
  % Qt may pick the axes at an antialiased rectangle border. Only provide a
  % geometry fallback for unowned canvas objects: owned parts dispatch their
  % own callback, and dispatching twice would complete Connect on one click.
  state = guidata (fig);
  object = get (fig, 'currentobject');
  if (isempty (state) || isempty (object) || ! isgraphics (object) ...
      || isappdata (object, 'ob_block_id'))
    return;
  endif
  if (object == state.axes)
    object_axes = object;
  else
    object_axes = ancestor (object, 'axes');
  endif
  if (isempty (object_axes) || object_axes != state.axes), return; endif
  point = get (state.axes, 'currentpoint'); point = point(1, 1:2);
  xlimits = sort (get (state.axes, 'xlim'));
  ylimits = sort (get (state.axes, 'ylim'));
  lower = [xlimits(1) ylimits(1)]; upper = [xlimits(2) ylimits(2)];
  if (any (! isfinite (point)) || any (point < lower) || any (point > upper)), return; endif
  pixels = getpixelposition (state.axes, true);
  padding = 5 * (upper-lower) ./ max ([1 1], pixels(3:4));
  diagram = ob_model_at (state.model, state.path);
  for id = numel (diagram.blocks):-1:1
    center = [diagram.blocks(id).x diagram.blocks(id).y];
    first = max (lower, center-[.105 .052]-padding);
    last = min (upper, center+[.105 .052]+padding);
    if (all (point >= first) && all (point <= last))
      ob_action (fig, 'select', id);
      return;
    endif
  endfor
endfunction

function [signals, accepted] = ob_edit_root_inputs (model)
  signals = {}; accepted = false;
  ids = find (strcmp ({model.blocks.type}, "Inport"));
  if (isempty (ids))
    errordlg ("Add an Inport block in the root diagram before configuring Inputs.", ...
              "No root inputs");
    return;
  endif
  numbers = zeros (1, numel (ids));
  for k = 1:numel (ids)
    number = model.blocks(ids(k)).value;
    if (! isnumeric (number) || ! isscalar (number) || ! isreal (number) ...
        || ! isfinite (number) || number < 1 || number != fix (number))
      errordlg ("Root Inports need positive integer port numbers. Use Edit to correct them.", ...
                "Invalid Root Input Ports");
      return;
    endif
    numbers(k) = number;
  endfor
  if (! isequal (sort (numbers), 1:numel (ids)))
    errordlg ("Root Inport numbers must be unique and consecutive from 1. Use Edit to renumber them, then configure Inputs.", ...
              "Invalid Root Input Ports");
    return;
  endif
  staged = cell (1, numel (ids));
  for port = 1:numel (ids)
    times = "[0; 1]"; values = "[0; 0]"; shape = "[1 1]"; method = "zoh";
    after = "hold";
    if (isfield (model, "inputs") && iscell (model.inputs) ...
        && port <= numel (model.inputs) && ! isempty (model.inputs{port}))
      current = model.inputs{port};
      if (isstruct (current) && isscalar (current))
        if (isfield (current, "t") && isnumeric (current.t)), times = mat2str (current.t, 17); endif
        if (isfield (current, "values") && isnumeric (current.values)), values = mat2str (current.values, 17); endif
        if (isfield (current, "shape") && isnumeric (current.shape)), shape = mat2str (current.shape, 17); endif
        if (isfield (current, "method") && ischar (current.method)), method = current.method; endif
        if (isfield (current, "zero_after") && current.zero_after), after = "zero"; endif
        if (isfield (current, "repeat_step")), after = sprintf ("repeat %.17g", current.repeat_step); endif
      endif
    endif
    defaults = {times, values, shape, method, after};
    title_text = sprintf ("Root input %d", port);
    answer = inputdlg ({"Times (Octave expression)", "Sample rows (one row per time)", ...
                       "Signal shape [rows cols]", "Interpolation: zoh or linear", ...
                       "After last sample: hold, zero or repeat T"}, ...
                       title_text, 1, defaults);
    if (isempty (answer)), return; endif
    try
      sample_times = evalin ("base", answer{1});
      sample_rows = evalin ("base", answer{2});
      sample_shape = evalin ("base", answer{3});
      after = lower (strtrim (answer{5}));
      if (! any (strcmp (after, {"hold", "zero"})) && ! strncmp (after, "repeat ", 7))
        error ("After last sample must be hold or zero, or repeat T with a sample interval T");
      endif
      staged{port} = ob_input_signal (sample_times, sample_rows, sample_shape, strtrim(answer{4}), strcmp (after, "zero"));
      if (strncmp (after, "repeat ", 7))
        staged{port}.repeat_step = str2double (after(8:end));
        staged{port} = ob_input_signal (staged{port});
      endif
      if (isfield (model, "port_shapes") && port <= numel (model.port_shapes) ...
          && ! isempty (model.port_shapes{port}))
        ob_check_port_shape (port, model.port_shapes{port}, staged{port}.shape);
      endif
    catch err
      errordlg (err.message, sprintf("Invalid root input %d", port));
      return;
    end_try_catch
  endfor
  % Commit only after every port was accepted and validated. A cancellation
  % or failure above leaves all existing datasets and undo history unchanged.
  signals = staged; accepted = true;
endfunction

function [block, rate, accepted] = ob_library_dialog (diagram, categorized)
  % Choose an add_block library path, edit its dialog parameters (Simulink
  % names and defaults) and build the block with ob_simulink ('library_block').
  block = []; rate = [0 0]; accepted = false;
  paths = ob_simulink ("library_paths");
  % One entry per block: Commonly Used Blocks repeats other libraries, and
  % ports, subsystems and From Workspace have their own controls.
  hidden = regexp (paths, '^simulink/(Commonly Used Blocks|Ports & Subsystems)/|/From Workspace$', 'once');
  paths = paths(cellfun (@isempty, hidden));
  if (categorized)
    groups = regexprep (paths, '/[^/]+$', '');
    names = unique (groups);
    [id, ok] = listdlg ("ListString", names, "SelectionMode", "single", ...
                        "Name", "Library categories", "PromptString", "Category:");
    if (! ok || isempty (id)), return; endif
    paths = paths(strcmp (groups, names{id}));
  endif
  [choice, ok] = listdlg ("ListString", paths, "SelectionMode", "single", ...
                          "Name", "Add library block", "PromptString", "Library block:", ...
                          "ListSize", [420 360]);
  if (! ok || isempty (choice)), return; endif
  source = paths{choice};
  if (strcmp (source, 'simulink/Sources/In1'))
    block = 'Inport'; accepted = true; return;
  elseif (strcmp (source, 'simulink/Sinks/Out1'))
    block = 'Outport'; accepted = true; return;
  endif
  name = regexprep (source, '^.*/', '');
  existing = {diagram.blocks.name}; base = name; counter = 1;
  while (any (strcmp (existing, name))), name = sprintf ("%s%d", base, counter); counter += 1; endwhile
  try
    [block, params, rate] = ob_simulink ("library_block", source, name);
    fields = fieldnames (params);
    if (! isempty (fields))
      values = cellfun (@(f) ob_param_text (params.(f)), fields, "UniformOutput", false);
      answer = inputdlg (strcat (fields, ":"), source, 1, values);
      if (isempty (answer)), return; endif
      changed = find (! strcmp (answer(:), values(:)));
      if (! isempty (changed))
        pairs = [fields(changed)'; answer(changed)'];
        [block, ~, rate] = ob_simulink ("library_block", source, name, pairs{:});
      endif
    endif
  catch err
    errordlg (err.message, "Invalid Library Block"); block = []; return;
  end_try_catch
  accepted = true;
endfunction

function text = ob_param_text (value)
  if (ischar (value)), text = value; else text = mat2str (value, 17); endif
endfunction

function [block, accepted] = ob_edit_subsystem (block)
  accepted = false;
  child = block.value;
  % Read defaults independently of existing execution metadata so settings can
  % repair a draft whose body/interface changed since the last configuration.
  plain = child;
  if (isfield (plain, "execution")), plain = rmfield (plain, "execution"); endif
  options = ob_execution_options (plain);
  if (isfield (child, "execution") && isstruct (child.execution) && isscalar (child.execution))
    for field = {"mode", "states", "outputs", "initial_outputs", "initial_control", "control"}
      if (isfield (child.execution, field{1})), options.(field{1}) = child.execution.(field{1}); endif
    endfor
  endif
  initial_text = ob_cell_expression (options.initial_outputs);
  control_text = options.initial_control;     % 'compatibility' stays text
  if (! ischar (control_text)), control_text = num2str (control_text, 17); endif
  % Per-Outport policies are shown and entered as a list ("held, reset").
  outputs_text = options.outputs;
  if (iscell (outputs_text)), outputs_text = strjoin (outputs_text, ", "); endif
  defaults = {block.name, options.mode, options.states, outputs_text, initial_text, control_text, options.control};
  answer = inputdlg ({"Name", "Mode: virtual, enabled, rising/falling/either (also enabled_ or reset_ prefixes)", ...
                     "States when re-enabled: held or reset", ...
                     "Outputs while disabled: held or reset, or one per Outport (for example, held, reset)", ...
                     "Initial outputs (Octave cell expression, one per Outport)", ...
                     "Initial trigger control (finite scalar, or compatibility: no trigger on first evaluation; ignored by enabled_ modes)", ...
                     "Control timing: sampled or continuous"}, ...
                     "Subsystem Settings", 1, defaults);
  if (isempty (answer)), return; endif
  initial_outputs = evalin ("base", answer{5});
  initial_control = strtrim (answer{6});
  if (strcmpi (initial_control, "compatibility")), initial_control = "compatibility";
  else initial_control = str2double (initial_control); endif
  outputs = regexp (strtrim (answer{4}), '[\s,;]+', 'split');
  outputs = outputs(! cellfun (@isempty, outputs));
  if (numel (outputs) == 1), outputs = outputs{1}; endif
  candidate = child;
  candidate.execution = struct ("mode", strtrim(answer{2}), "states", strtrim(answer{3}), ...
                                "outputs", {outputs}, "initial_outputs", {initial_outputs}, ...
                                "initial_control", initial_control, "control", strtrim(answer{7}));
  candidate.execution = ob_execution_options (candidate);
  ob_validate_model (candidate, false);
  block.name = answer{1}; block.value = candidate;
  accepted = true;
endfunction

function text = ob_cell_expression (values)
  if (! iscell (values)), error ("Initial subsystem outputs must be a cell array."); endif
  elements = cell (1, numel (values));
  for k = 1:numel (values)
    elements{k} = mat2str (values{k}, 17);
  endfor
  text = ["{" strjoin(elements, ", ") "}"];
endfunction

function mode = ob_subsystem_mode (block)
  mode = "virtual";
  if (strcmp (block.type, "Subsystem") && isfield (block.value, "execution") ...
      && isstruct (block.value.execution) && isscalar (block.value.execution) ...
      && isfield (block.value.execution, "mode") && ischar (block.value.execution.mode))
    mode = block.value.execution.mode;
  endif
endfunction

function yes = ob_has_sample_time (block)
  yes = any (strcmp (block.type, {"Unit Delay", "Discrete Integrator", "Rate Transition"}));
  if (strcmp (block.type, "Subsystem"))
    execution = struct ();
    if (isfield(block.value,'execution')), execution = block.value.execution; endif
    continuous = isstruct(execution) && isscalar(execution) ...
                 && isfield(execution,'control') && strcmp(execution.control,'continuous');
    yes = !strcmp(ob_subsystem_mode(block),'virtual') && !continuous;
  endif
endfunction

function prompt = ob_control_prompt (type)
  if (strcmp (type, "Switch"))
    prompt = "Threshold (input 2 >= threshold selects input 1; otherwise input 3):";
  else
    prompt = sprintf ("%s limits [lower upper]:", type);
  endif
endfunction

function [value, accepted] = ob_advanced_dialog (type, value)
  % Parameter dialog for Transport Delay and Limited Integrator blocks.
  accepted = false;
  raw = struct ();
  if (isstruct (value)), raw = value; endif
  if (strcmp (type, "Transport Delay"))
    params = struct ("delay", 1, "initial", 0);
    if (! isempty (value)), params = ob_block_parameters (struct ("type", type, "value", value)); endif
    answer = inputdlg ({"Delay time in seconds (> 0):", "Initial output (Octave expression):"}, ...
                       "Transport Delay", 1, {ob_value_text(params.delay), ob_value_text(params.initial)});
    if (isempty (answer)), return; endif
    try
      delay = evalin ("base", answer{1}); initial = evalin ("base", answer{2});
      candidate = struct ("delay", delay, "initial", initial);
      if (isnumeric (delay) && isscalar (delay) && isnumeric (initial) && isscalar (initial))
        candidate = double ([delay initial]);
      endif
      ob_block_parameters (struct ("type", type, "value", candidate));
    catch err
      errordlg (err.message, "Invalid Transport Delay"); return;
    end_try_catch
  else
    params = struct ("initial", 0, "lower", -Inf, "upper", Inf, "reset", "none");
    if (! isempty (value)), params = ob_block_parameters (struct ("type", type, "value", value)); endif
    if (isfield (raw, "initial")), params.initial = raw.initial; endif
    answer = inputdlg ({"Initial state (Octave expression):", "Lower limit (-Inf for none):", ...
                        "Upper limit (Inf for none):", "Reset: none, rising, falling, either, level, or level hold"}, ...
                       "Limited Integrator", 1, ...
                       {ob_value_text(params.initial), ob_value_text(params.lower), ...
                        ob_value_text(params.upper), params.reset});
    if (isempty (answer)), return; endif
    try
      candidate = struct ("initial", evalin ("base", answer{1}), ...
                          "lower", evalin ("base", answer{2}), ...
                          "upper", evalin ("base", answer{3}), ...
                          "reset", strtrim (answer{4}));
      ob_block_parameters (struct ("type", type, "value", candidate));
    catch err
      errordlg (err.message, "Invalid Limited Integrator"); return;
    end_try_catch
  endif
  value = candidate; accepted = true;
endfunction

function text = ob_advanced_summary (block)
  try
    params = ob_block_parameters (block);
  catch
    text = "invalid parameters"; return;
  end_try_catch
  if (strcmp (block.type, "Transport Delay"))
    text = sprintf ("delay %s, initial %s", ob_value_text (params.delay), ob_value_text (params.initial));
  else
    text = sprintf ("x0 %s, limits [%s, %s]", ob_value_text (params.initial), ...
                    ob_value_text (params.lower), ob_value_text (params.upper));
    if (! strcmp (params.reset, "none"))
      text = [text sprintf(", %s reset (input 2)", params.reset)];
    endif
  endif
endfunction

function ob_validate_control_parameter (type, value)
  if (! isnumeric (value) || ! isreal (value) || isempty (value) ...
      || any (! isfinite (value(:))))
    error ("%s needs a finite real numeric parameter.", type);
  endif
  if (strcmp (type, "Step"))
    if (! isvector (value) || numel (value) != 3), error ("Step needs [time initial final]."); endif
  elseif (strcmp (type, "Switch"))
    if (! isscalar (value)), error ("Switch threshold must be a finite real scalar."); endif
  elseif (any (strcmp (type, {"Saturation", "Dead Zone"})) ...
          && (! isvector (value) || numel (value) != 2 || value(1) > value(2)))
    error ("%s limits must be [lower upper] with lower <= upper.", type);
  endif
endfunction

function snapshot = ob_snapshot (state)
  snapshot = struct ("model", state.model, "config", state.config, "options", state.options);
endfunction

function state = ob_record (state, before)
  state.undo{end + 1} = before;
  if (numel (state.undo) > 50), state.undo(1) = []; endif
  state.redo = {};
endfunction

function yes = ob_discard (state)
  yes = isequal (state.saved, ob_snapshot (state));
  if (! yes)
    answer = questdlg ("Discard unsaved changes? Use Save to keep them.", ...
                       "Unsaved diagram", "Discard", "Cancel", "Cancel");
    yes = strcmp (answer, "Discard");
  endif
endfunction

function ob_close (fig)
  state = guidata (fig);
  if (isempty (state) || ob_discard (state)), delete (fig); endif
endfunction

function centers = block_centers (diagram)
  centers = [[diagram.blocks.x]' [diagram.blocks.y]'];
endfunction

function cache = update_routes (cache, routes, wires)
  % Move only the wires whose route changed; the line and arrow objects
  % are kept.
  for k = reshape (wires, 1, [])
    points = routes{k}; old = cache.routes{k};
    if (rows (points) == rows (old))
      changed = any (points != old, 1);
      if (! any (changed)), continue; endif
    else
      changed = [true true];
    endif
    if (all (changed))
      set (cache.wires(k,1), 'xdata', points(:,1), 'ydata', points(:,2));
    elseif (changed(1))
      set (cache.wires(k,1), 'xdata', points(:,1));
    else
      set (cache.wires(k,1), 'ydata', points(:,2));
    endif
    % Moving the source usually leaves the destination arrow unchanged.
    if (all (points(end,:) == old(end,:)) ...
        && points(end,2) == points(end-1,2) && old(end,2) == old(end-1,2) ...
        && points(end,1)-points(end-1,1) > .001 && old(end,1)-old(end-1,1) > .001)
      continue;
    endif
    corners = arrow_corners (points);
    set (cache.wires(k,2), 'xdata', corners(:,1), 'ydata', corners(:,2));
  endfor
  cache.routes = routes;
endfunction

function handles = draw_signal (ax, points)
  color = [0.28 0.36 0.55];
  corners = arrow_corners (points);
  wire = line (ax, points(:, 1), points(:, 2), "color", color, "linewidth", 1.6);
  arrow = patch ("parent", ax, "xdata", corners(:, 1), "ydata", corners(:, 2), ...
                 "facecolor", color, "edgecolor", color);
  handles = [wire arrow];
  % Wires are not selectable in this editor. They must not swallow a click
  % where retained geometry overlaps a block after a drag.
  set (handles, 'hittest', 'off', 'pickableparts', 'none');
endfunction

function corners = arrow_corners (points)
  % Arrowhead at the target port, along the last segment of the route.
  finish = points(end, :);
  start = points(end - 1, :);
  direction = finish - start;
  segment_length = norm (direction);
  if (segment_length > 0.001)
    unit = direction / segment_length;
    perpendicular = [-unit(2), unit(1)];
    base = finish - 0.018 * unit;
    corners = [finish; base + 0.007 * perpendicular; ...
               base - 0.007 * perpendicular];
  else
    corners = NaN(3,2);
  endif
endfunction

function offset = port_offset (port, count)
  if (count <= 1), offset = 0; else offset = 0.036 - 0.072 * (port - 1) / (count - 1); endif
endfunction

function handles = draw_port (ax, x, y, port, side)
  marker = line (ax, x, y, "marker", "o", "markersize", 4, "color", [0.2 0.3 0.5], ...
        "markerfacecolor", "white");
  label = text (x + side * 0.012, y, num2str(port), "parent", ax, ...
        "horizontalalignment", "center", "fontsize", 7);
  handles = [marker label];
endfunction

function ports = ob_choose_ports (diagram, source, target, mode)
  edges = ob_edges (diagram);
  matches = edges(edges(:, 1) == source & edges(:, 3) == target, :);
  if (strcmp (mode, "disconnect") && rows (matches) == 1)
    ports = matches(1, [2 4]); return;
  endif
  [~, outputs] = ob_block_ports (diagram.blocks(source));
  inputs = ob_block_ports (diagram.blocks(target));
  ports = [1 1];
  while (any (edges(:, 3) == target & edges(:, 4) == ports(2)))
    ports(2) += 1;
  endwhile
  if (strcmp (mode, "disconnect")), ports = [1 1]; endif
  if (outputs > 1 || inputs > 1)
    answer = inputdlg ({"Source output port", "Destination input port"}, "Signal Ports", 1, ...
                       {num2str(ports(1)), num2str(ports(2))});
    if (isempty (answer)), ports = []; return; endif
    ports = cellfun (@str2double, answer);
  endif
endfunction

function blocks = ob_store_block (blocks, id, block)
  % Struct arrays share a schema. Preserve every existing extension field
  % while allowing new Function output metadata in legacy five-field models.
  names = fieldnames (blocks);
  supplied = fieldnames (block);
  for k = 1:numel (supplied)
    if (! any (strcmp (names, supplied{k}))), names{end + 1, 1} = supplied{k}; endif
  endfor
  if (isempty (blocks))
    template = struct ();
    for k = 1:numel (names), template.(names{k}) = []; endfor
    blocks = repmat (template, size (blocks));
  else
    for k = 1:numel (names)
      if (! isfield (blocks, names{k}))
        for item = 1:numel (blocks), blocks(item).(names{k}) = []; endfor
      endif
    endfor
  endif
  for k = 1:numel (names)
    if (! isfield (block, names{k})), block.(names{k}) = []; endif
  endfor
  blocks = orderfields (blocks, names);
  block = orderfields (block, names);
  blocks(id) = block;
endfunction
