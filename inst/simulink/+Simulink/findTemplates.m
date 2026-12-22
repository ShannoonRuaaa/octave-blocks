function list = findTemplates (folder = pwd ())
  % FINDTEMPLATES  Find .sltx template files in a directory and return metadata structs.
  files = dir (fullfile (folder, '*.sltx'));
  list = struct ('FileName', {}, 'Title', {}, 'Description', {}, 'Author', {}, 'Group', {});
  for k = 1:numel (files)
    fp = fullfile (folder, files(k).name);
    try
      s = load (fp);
      if (isfield (s, 'ob_template') && isfield (s.ob_template, 'Metadata'))
        m = s.ob_template.Metadata;
        list(end+1) = struct ('FileName', fp, 'Title', m.Title, 'Description', m.Description, ...
                              'Author', m.Author, 'Group', m.Group);
      endif
    catch
    end_try_catch
  endfor
endfunction
