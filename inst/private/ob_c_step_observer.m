function api = ob_c_step_observer (stiff)
  % Both exporters expose the same per-instance accepted-step callback.
  name = 'ode45';
  if (stiff), name = 'ida'; endif
  callback = ['ob_' name '_observer'];
  api.type = ['typedef int (*' callback ')(double time, const double *state, size_t count, void *user);'];
  api.fields = ['  ' callback ' observe_step; void *observer_user;'];
  api.setter = {
    ['int ob_model_set_' name '_observer(ob_model *model, ' callback ' observer, void *user) {'], ...
    '  if (!model || !model->initialized) return OB_BAD_ARGUMENT;', ...
    '  model->observe_step = observer; model->observer_user = user;', ...
    '  return OB_OK;', '}'};
endfunction
