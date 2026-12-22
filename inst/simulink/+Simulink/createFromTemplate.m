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
  s = load (template_file);
  if (! isfield (s, 'ob_template'))
    error ('ob_simulink:InvalidParameter', 'Simulink.createFromTemplate: ''%s'' is not a valid template', template_file);
  endif
  tmp_dir = tempname ();
  mkdir (tmp_dir);
  tmp_mat = fullfile (tmp_dir, [new_name '.mat']);
  payload = s.ob_template.Payload;
  save ('-binary', tmp_mat, '-struct', 'payload');
  ob_simulink ('load_system', tmp_mat);
  delete (tmp_mat);
  rmdir (tmp_dir);
  h = ob_simulink ('getSimulinkBlockHandle', new_name);
endfunction
