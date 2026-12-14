function state = ob_conditional_flow (model, state, inputs, time, left_limit, flow = struct (), descriptor = [])
  % A minor-stage flow evaluation never changes enable/trigger or sample history.
  if (! state.initialized || ! state.was_enabled), return; endif
  if (isempty(descriptor)), descriptor = ob_event_execution(model); endif
  count = descriptor.input_ports;
  if (numel (inputs) != count + 1)
    error ('ob_run: conditional Subsystem needs its data ports followed by one control port');
  endif
  signals = ob_conditional_inputs (inputs, time, count);
  state.child.model.inputs = signals;
  [state.child.current, state.child.states] = ob_runtime_eval (state.child.model, ...
      state.child.edges, state.child.order, time, state.child.states, left_limit, [], [], struct (), flow);
  state.child.time = time;
  state = ob_refresh_conditional_outputs (model,state,descriptor);
endfunction
