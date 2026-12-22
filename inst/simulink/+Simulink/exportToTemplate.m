function out_file = exportToTemplate (sys, template_file, varargin)
  % EXPORTTOTEMPLATE  Export a loaded model as a reusable Simulink template (.sltx).
  [d, n, e] = fileparts (template_file);
  if (isempty (e)), e = '.sltx'; endif
  if (isempty (d)), d = pwd (); endif
  out_file = fullfile (d, [n e]);
  meta = struct ('Title', n, 'Description', '', 'Author', '', 'Group', 'My Templates', ...
                 'SourceModel', sys, 'Created', datestr (now (), 'yyyy-mm-dd HH:MM:SS'));
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin)), meta.(varargin{k}) = varargin{k+1}; endif
  endfor
  tmp_mat = [tempname() '.mat'];
  ob_simulink ('template_snapshot', sys, tmp_mat);
  cleanup = onCleanup (@() delete (tmp_mat));
  model_blob = load (tmp_mat);
  clear cleanup;
  ob_template = struct ('Metadata', meta, 'Payload', model_blob);
  save ('-binary', out_file, 'ob_template');
endfunction
