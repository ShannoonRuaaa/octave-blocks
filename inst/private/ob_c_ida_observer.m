function api = ob_c_ida_observer ()
  % Both exporters expose the same per-instance accepted-step callback.
  api.type = 'typedef int (*ob_ida_observer)(double time, const double *state, size_t count, void *user);';
  api.fields = '  ob_ida_observer observe_ida; void *observer_user;';
  api.setter = {
    'int ob_model_set_ida_observer(ob_model *model, ob_ida_observer observer, void *user) {', ...
    '  if (!model || !model->initialized) return OB_BAD_ARGUMENT;', ...
    '  model->observe_ida = observer; model->observer_user = user;', ...
    '  return OB_OK;', '}'};
endfunction
