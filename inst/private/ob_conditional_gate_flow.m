function state = ob_conditional_gate_flow (model, state, inputs, time, events)
  % Refresh an active ancestor and dispatch accepted descendant controls only.
  % Its inherited discrete state is not captured/committed by this operation.
  if (! state.initialized || ! state.was_enabled), return; endif
  descriptor = ob_event_execution (model, events);
  ob_conditional_signals (inputs, descriptor.input_ports, ob_is_combined_mode (descriptor.options.mode));
  signals = ob_conditional_inputs (inputs, time, descriptor.input_ports);
  state.child = ob_runtime_engine ('gate-hit',state.child,time,signals,events);
  state = ob_refresh_conditional_outputs (model,state,descriptor);
endfunction
