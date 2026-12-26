function api = ob_c_step_observer (solver)
  % Both exporters expose the same per-instance accepted-step callback.
  name = solver;
  if (strcmp (solver,'ode15s')), name = 'ida'; endif
  callback = ['ob_' name '_observer'];
  api.type = ['typedef int (*' callback ')(double time, const double *state, size_t count, void *user);'];
  api.fields = ['  ' callback ' observe_step; void *observer_user;'];
  api.setter = {
    ['int ob_model_set_' name '_observer(ob_model *model, ' callback ' observer, void *user) {'], ...
    '  if (!model || !model->initialized) return OB_BAD_ARGUMENT;', ...
    '  model->observe_step = observer; model->observer_user = user;', ...
    '  return OB_OK;', '}'};
  if (strcmp (solver,'ode23'))
    % Earlier ode23 exports shared the ode45 spelling. Both setters
    % register the same per-model callback, including when clearing it.
    api.type = [api.type char(10) 'typedef ob_ode23_observer ob_ode45_observer;'];
    api.setter = [api.setter { ...
      'int ob_model_set_ode45_observer(ob_model *m, ob_ode45_observer cb, void *user) {', ...
      '  return ob_model_set_ode23_observer(m, cb, user);', '}'}];
  endif
endfunction
