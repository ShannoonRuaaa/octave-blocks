function h = createFromTemplate (template_file, varargin)
  % CREATEFROMTEMPLATE  Create a new model in memory from a .sltx template file.
  [d, n, e] = fileparts (template_file);
  if (isempty (e)), template_file = [template_file '.sltx']; endif
  if (! exist (template_file, 'file'))
    error ('ob_simulink:NotFound', 'Simulink.createFromTemplate: template ''%s'' not found', template_file);
  endif
  new_name = 'untitled';
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin) && strcmpi (varargin{k}, 'Name'))
      new_name = varargin{k+1};
    endif
  endfor
  if (! isvarname (new_name))
    error ('ob_simulink:InvalidParameter', 'Template model name must be a valid identifier');
  endif
  if (ob_simulink ('bdIsLoaded', new_name))
    error ('ob_simulink:NameInUse', 'A model with this name is already open');
  endif
  s = load (template_file);
  if (! isfield (s, 'ob_template'))
    error ('ob_simulink:InvalidParameter', 'Simulink.createFromTemplate: ''%s'' is not a valid template', template_file);
  endif
  tmp_dir = tempname ();
  [ok, msg] = mkdir (tmp_dir);
  if (! ok || ! isempty (msg)), error ('ob_simulink:Template', 'Cannot create temporary folder'); endif
  cleanup_dir = onCleanup (@() rmdir (tmp_dir));
  tmp_mat = fullfile (tmp_dir, [new_name '.mat']);
  payload = s.ob_template.Payload;
  save ('-binary', tmp_mat, '-struct', 'payload');
  cleanup_file = onCleanup (@() delete (tmp_mat));
  ob_simulink ('load_template', tmp_mat);
  clear cleanup_file cleanup_dir;
  h = ob_simulink ('getSimulinkBlockHandle', new_name);
endfunction
