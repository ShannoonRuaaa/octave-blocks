function ob_raspi_panel (editor)
  % Keep the mapping and hardware permission outside the diagram and undo stack.
  key = 'ob_gpio_panel';
  panel = getappdata (editor,key);
  if (! isempty (panel) && ishghandle (panel)), figure (panel); return; endif
  panel = figure ('name','Raspberry Pi | Digital GPIO','numbertitle','off', ...
                  'menubar','none','toolbar','none','position',[180 180 650 470], ...
                  'tag',key,'resize','off','integerhandle','off');
  setappdata (editor,key,panel);
  label ('BCM pins in root port order. Separate numbers with spaces. Leave unused directions blank.',430);
  field ('Input pins', 'inputs',390);
  field ('Output pins','outputs',350);
  field ('Board variable','board',310);
  label ('Use a raspi object or gpiod configuration from the workspace. Preview stays offline.',277);
  uicontrol (panel,'style','pushbutton','string','Preview offline','position',[20 230 180 34], ...
             'callback',@(s,e) run_gpio (panel,editor,false),'tag','preview');
  uicontrol (panel,'style','pushbutton','string','Review live run...','position',[213 230 180 34], ...
             'callback',@(s,e) run_gpio (panel,editor,true),'tag','live');
  uicontrol (panel,'style','pushbutton','string','Stop','position',[406 230 110 34], ...
             'callback',@(s,e) setappdata (panel,'stop',true),'tag','stop','enable','off');
  uitable (panel,'tag','samples','position',[20 68 610 148],'data',[]);
  uicontrol (panel,'style','text','horizontalalignment','left','position',[20 8 610 52], ...
             'tag','status','string','Uses the current root diagram and simulation time grid with the default GPIO solver.');

  function label (caption,y)
    uicontrol (panel,'style','text','horizontalalignment','left', ...
               'position',[20 y 610 28],'string',caption);
  endfunction
  function field (caption,tag,y)
    uicontrol (panel,'style','text','horizontalalignment','left','position',[20 y 124 24],'string',caption);
    uicontrol (panel,'style','edit','horizontalalignment','left','position',[150 y 480 30],'tag',tag);
  endfunction
endfunction

function run_gpio (panel,editor,live)
  control = @(tag) findobj (panel,'tag',tag);
  status = control ('status');
  fields = [control('inputs'); control('outputs'); control('board'); control('preview'); control('live')];
  if (strcmp (get (control ('stop'),'enable'),'on')), return; endif
  setappdata (panel,'stop',false);
  set (fields,'enable','off');
  set (control ('stop'),'enable','on');
  set (control ('samples'),'data',[],'columnname',{});
  unwind_protect
    try
      if (! ishghandle (editor)), error ('The diagram has been closed.'); endif
      state = guidata (editor);
      inputs = parse_pins (get (control ('inputs'),'string'));
      outputs = parse_pins (get (control ('outputs'),'string'));
      c = state.config;
      t = ob_time_grid (c(1),c(2),c(3));
      options = struct ('stop_requested',@() stopped (panel,editor));
      if (live)
        name = strtrim (get (control ('board'),'string'));
        if (! isvarname (name) || ! any (strcmp (name,evalin ('base','who ()'))))
          error ('Enter the name of an existing raspi variable. No expressions are evaluated.');
        endif
        board = evalin ('base',name);
        if (isstruct (board))
          spec = ob_gpiod_board (board);
          address = [spec.DeviceAddress ' / ' spec.chip];
        elseif (isa (board,'raspi') && isscalar (board))
          address = board.DeviceAddress;
        else
          error ('The selected variable must be a connected raspi object.');
        endif
        prompt = sprintf (['Board %s (%s)\n%s\n%s\n' ...
                           '%d samples over %g seconds. Check wiring before continuing.'], ...
                          name,address,mapping (state.model,'Inport',inputs,'Read'), ...
                          mapping (state.model,'Outport',outputs,'Write'),numel(t),t(end)-t(1));
        answer = questdlg (prompt,'Confirm physical GPIO','Run live','Cancel','Cancel');
        if (! strcmp (answer,'Run live')), set (status,'string','Cancelled.'); return; endif
        options.board = board;
        options.allow_writes = ! isempty (outputs);
      endif
      set (status,'string','Running digital GPIO...');
      result = ob_raspi_run (state.model,t,inputs,outputs,options);
      if (! ishghandle (panel)), return; endif
      names = [{'Time (s)'}, pin_labels('In',inputs), pin_labels('Out',outputs)];
      rows = [result.t result.inputs result.outputs];
      if (live), names{end+1} = 'Elapsed (s)'; rows = [rows result.elapsed]; endif
      set (control ('samples'),'columnname',names,'data',rows);
      outcome = 'Completed';
      if (result.stopped), outcome = 'Stopped'; endif
      message = sprintf ('%s %s run after %d samples.',outcome,result.mode,numel(result.t));
      if (! isempty (result.release_errors))
        message = ['Pin release failed. Check the board before running again. ' ...
                   strjoin(result.release_errors, ', ')];
      endif
      set (status,'string',message);
    catch err
      if (ishghandle (panel)), set (status,'string',err.message); endif
    end_try_catch
  unwind_protect_cleanup
    if (ishghandle (panel))
      set (fields,'enable','on');
      set (control ('stop'),'enable','off');
    endif
  end_unwind_protect
endfunction

function text = mapping (model,kind,pins,verb)
  blocks = model.blocks(strcmp ({model.blocks.type},kind));
  if (numel (blocks) != numel (pins))
    error ('Supply one BCM pin for each root %s.',kind);
  endif
  text = [verb ' pins (none)'];
  if (isempty (pins)), return; endif
  [numbers,order] = sort ([blocks.value]);
  lines = cell (1,numel (pins));
  for k = 1:numel (pins)
    lines{k} = sprintf ('%s BCM %d    %s %d (%s)',verb,pins(k),kind,numbers(k),blocks(order(k)).name);
  endfor
  text = strjoin (lines,"\n");
endfunction

function yes = stopped (panel,editor)
  drawnow ();
  yes = ! ishghandle (panel) || ! ishghandle (editor) || getappdata (panel,'stop');
endfunction

function pins = parse_pins (s)
  s = strtrim (s);
  if (isempty (s)), pins = []; return; endif
  if (isempty (regexp (s,'^[0-9]+(\s+[0-9]+)*$','once')))
    error ('Use space-separated BCM pin numbers.');
  endif
  pins = str2double (strsplit (s));
endfunction

function names = pin_labels (prefix,pins)
  names = arrayfun (@(pin) sprintf ('%s BCM %d',prefix,pin),reshape(pins,1,[]),'uniformoutput',false);
endfunction
