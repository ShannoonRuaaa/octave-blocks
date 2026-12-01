function capture_readme_images (directory = ...
    fullfile (fileparts (fileparts (mfilename ("fullpath"))), "doc", "images"))
  ## Refresh real editor canvases and the numerical plot. The full editor
  ## screenshot, including toolbar controls, needs a native window capture.
  if (! exist (directory, "dir")), mkdir (directory); endif
  ob_setup ();
  graphics_toolkit ("qt");
  models = {ob_oscillator(), ob_multirate_example(), ob_control_example()};
  images = {"editor-canvas.png", "rate-routing.png", "control-routing.png"};
  for k = 1:numel (models)
    fig = octave_blocks (models{k});
    canvas = [];
    unwind_protect
      drawnow ();
      state = guidata (fig);
      canvas = figure ("visible", "off", "color", "white", ...
                       "position", [100 100 1100 360]);
      axes_copy = copyobj (state.axes, canvas);
      ## Render the actual editor objects with room for outer port labels.
      set (axes_copy, "units", "normalized", "position", [.02 .06 .96 .88], ...
                      "xlim", [-0.04 1.08], "ylim", [0 1]);
      print (canvas, fullfile (directory, images{k}), "-dpng", "-r130");
    unwind_protect_cleanup
      if (! isempty (canvas) && isgraphics (canvas)), delete (canvas); endif
      delete (fig);
    end_unwind_protect
  endfor
  model = ob_oscillator ();
  result = ob_run (model, 0:0.02:12);
  fig = figure ("visible", "off", "color", "white", "position", [100 100 1100 480]);
  unwind_protect
    values = ob_scope_data (result, 4);
    plot (result.t, cos (result.t), "--", "color", [.55 .62 .72], "linewidth", 2);
    hold on;
    plot (result.t, values, "color", [.05 .40 .62], "linewidth", 2);
    grid on;
    box off;
    xlabel ("Time (s)");
    ylabel ("Position");
    title ("Oscillator: simulated position and analytical reference");
    legend ({"cos(t) reference", "Octave Blocks RK4"}, "location", "northeast");
    set (gca, "fontsize", 12);
    print (fig, fullfile (directory, "oscillator.png"), "-dpng", "-r130");
    assert (max (abs (values(:) - cos (result.t(:)))) < 1e-6);
  unwind_protect_cleanup
    delete (fig);
  end_unwind_protect
endfunction
