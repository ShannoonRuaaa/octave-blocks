## Octave Blocks
##
## Visual editor
##   octave_blocks               - Open the visual block diagram editor
## Simulation
##   ob_run                      - Simulate a model at requested output times
##   ob_run_logged               - Log selected outputs with interpreted or native solvers
##   ob_runtime_init             - Initialize a resumable simulation context
##   ob_runtime_step             - Advance a simulation context
##   ob_runtime_outputs          - Read a context's current signal values
##   ob_scope_data               - Flatten logged signals into numeric traces
##   ob_scope_csv                - Export a logged signal with optional sample stride
##   ob_scope_paths              - Find Scopes in a model hierarchy
##   ob_signal_values            - Read logged samples with their original shapes
##   ob_accelerate               - Run supported models with cached compiled C
## Raspberry Pi digital I/O
##   ob_raspi_run                - Bind diagram ports to mock or live digital GPIO
##   ob_raspi_example            - Build a button-to-LED example diagram
## Programmatic modeling
##   ob_simulink                 - Dispatch Simulink-style modeling commands
##   ob_simulink_setup           - Opt in to Simulink-named command wrappers
##   ob_simulink_atan2           - Simulink angle at the signed-zero origin
##   ob_simulink_fcn_builtin     - Default built-in/Fcn expression
##   ob_simulink_fcn_default     - Default Simulink Fcn expression
##   ob_simulink_log             - Simulink natural logarithm
##   ob_simulink_log10           - Simulink base-10 logarithm
##   ob_simulink_asin            - Simulink inverse sine
##   ob_simulink_acos            - Simulink inverse cosine
##   ob_simulink_reciprocal      - Simulink reciprocal
##   ob_simulink_lower           - Lower Saturation limit with scalar expansion
##   ob_simulink_upper           - Upper Saturation limit with scalar expansion
##   ob_simulink_sqrt            - Simulink square root with positive zero
## Simulink-style commands (opt in with ob_simulink_setup)
##   new_system                  - Create a model
##   load_system                 - Load a saved model
##   open_system                 - Open a model in the editor
##   close_system                - Close a model, saving or discarding changes
##   save_system                 - Save a model
##   bdIsLoaded                  - Test whether a model is loaded
##   bdclose                     - Discard and close loaded models
##   add_block                   - Add or copy a block
##   delete_block                - Delete a block
##   add_line                    - Connect block ports
##   delete_line                 - Disconnect block ports
##   get_param                   - Read model or block parameters
##   set_param                   - Set model or block parameters
##   find_system                 - Find models and blocks by their parameters
##   sim                         - Simulate a loaded model
## Models and connections
##   ob_connect                  - Connect model block ports
##   ob_disconnect               - Remove a model connection
##   ob_load_model               - Load and validate a saved model
##   ob_save_model               - Validate and save a model
##   ob_model_at                 - Read a subsystem diagram by path
##   ob_set_model_at             - Replace a subsystem diagram by path
##   ob_edges                    - Return canonical port connections
## Subsystem and signal builders
##   ob_subsystem_template       - Build an Inport--Gain--Outport subsystem
##   ob_input_signal             - Create an external input dataset
##   ob_input_value              - Evaluate an external input dataset
##   ob_state_space              - Build a continuous state-space system
##   ob_hybrid_loop              - Connect sampled feedback to a plant
##   ob_check_diagram            - Check signal dimensions and direct loops
##   ob_luenberger_observer      - Estimate states from controls and measurements
##   ob_rc                       - Build an RC low-pass circuit
##   ob_rlc                      - Build a series RLC circuit
##   ob_dc_motor                 - Model armature voltage to shaft speed
##   ob_transfer_function        - Build a continuous transfer function
##   ob_pid_controller           - Build a PID controller
##   ob_pid_controller_2dof      - Build a two-degree-of-freedom PID controller
##   ob_zero_pole                - Build a zero-pole-gain system
##   ob_discrete_state_space     - Build a discrete state-space system
##   ob_discrete_transfer_function - Build a discrete transfer function
##   ob_discrete_filter          - Build a discrete filter in powers of z^-1
##   ob_c2d_state_space          - Discretize state-space matrices
##   ob_lookup_table_1d          - Build a one-dimensional lookup table
##   ob_lookup_table_2d          - Build a two-dimensional lookup table
##   ob_rate_limiter             - Build a sampled slew limiter
##   ob_relay                    - Build a sampled hysteresis relay
##   ob_hit_crossing             - Build a threshold hit-crossing detector
##   ob_atomic_feedthrough       - Experimental structural feedthrough diagnostic
##   ob_first_order_filter       - Build a continuous or discrete filter
##   ob_discrete_fir             - Experimental FIR filter with fixed or varying weights
##   ob_moving_average           - Experimental sliding-window average
##   ob_second_order_integrator  - Build a second-order integrator
##   ob_rate_transition          - Build Integrity/Deterministic transfer modes
## Nonlinear and logic builders
##   ob_backlash                 - Build a backlash subsystem
##   ob_quantizer                - Build a quantizer subsystem
##   ob_minmax                   - Build a multiple-input MinMax subsystem
##   ob_saturation_dynamic       - Build a Saturation Dynamic subsystem
##   ob_dead_zone_dynamic        - Build a Dead Zone Dynamic subsystem
##   ob_sign                     - Build a signum subsystem
##   ob_coulomb_viscous_friction  - Build a Coulomb and viscous friction subsystem
##   ob_relational_operator      - Build a relational comparison subsystem
##   ob_logical_operator         - Build a logical operation subsystem
##   ob_bias                     - Add a scalar bias offset preserving signal shape
##   ob_unary_minus              - Negate a signal element-by-element
##   ob_slider_gain              - Apply a bounded scalar slider gain
##   ob_polynomial               - Evaluate a polynomial via Horner's scheme
##   ob_dot_product              - Compute the real inner product of two vectors
##   ob_reciprocal_sqrt          - Compute 1 ./ sqrt(u)
##   ob_signed_sqrt              - Compute sign(u) .* sqrt(abs(u))
##   ob_sum_of_elements          - Sum all elements of a signal into a scalar
##   ob_product_of_elements      - Multiply all elements of a fixed-width vector
##   ob_minmax_running_resettable - Track resettable running minimum or maximum
##   ob_sine_wave_function       - Evaluate amplitude*sin(frequency*u + phase) + bias
##   ob_compare_to_constant      - Compare a signal against a constant
##   ob_compare_to_zero          - Compare a signal against zero
##   ob_interval_test            - Test whether a signal lies within a static interval
##   ob_interval_test_dynamic    - Test whether a signal lies within dynamic bounds
##   ob_detect_change            - Detect discrete sample changes
##   ob_detect_increase          - Detect discrete sample increases
##   ob_detect_decrease          - Detect discrete sample decreases
##   ob_detect_rise_positive     - Detect rising crossings into strictly positive values
##   ob_detect_rise_nonnegative  - Detect rising crossings into nonnegative values
##   ob_detect_fall_negative     - Detect falling crossings into strictly negative values
##   ob_detect_fall_nonpositive  - Detect falling crossings into nonpositive values
##   ob_combinatorial_logic      - Evaluate a truth table on binary vector inputs
##   ob_shift_arithmetic         - Apply a power-of-two arithmetic shift
##   ob_wrap_to_zero             - Wrap signal values above a threshold to zero
##   ob_pwm                      - Generate sawtooth- or triangle-carrier PWM
##   ob_discrete_zero_pole       - Build a discrete zero-pole transfer function
##   ob_transfer_fcn_first_order - Build a unity-DC discrete first-order lag
##   ob_transfer_fcn_lead_or_lag - Build a unity-DC discrete lead/lag compensator
##   ob_transfer_fcn_real_zero   - Build a discrete real-zero filter
##   ob_difference               - Compute discrete backward difference u[k] - u[k-1]
##   ob_discrete_derivative      - Compute scaled discrete backward derivative
##   ob_tapped_delay             - Output a vector of N consecutive unit delays
##   ob_first_order_hold         - Reconstruct a signal via first-order hold
##   ob_unit_delay_enabled       - Build an enabled unit delay
##   ob_unit_delay_resettable    - Build a resettable unit delay
##   ob_derivative               - Build a filtered continuous derivative
##   ob_second_order_integrator_limited - Build a limited second-order integrator
##   ob_prelookup                - Compute 1-D breakpoint index and fraction
##   ob_interpolation_prelookup  - Interpolate a 1-D table from index and fraction
## Signal routing and source builders
##   ob_mux                      - Combine signals into a column vector
##   ob_demux                    - Split a column vector into signals
##   ob_selector                 - Select, reorder, or repeat fixed vector channels
##   ob_vector_concatenate       - Concatenate vector or scalar signals
##   ob_assignment               - Replace fixed indices of a vector signal
##   ob_multiport_switch         - Select a signal by an index
##   ob_manual_switch            - Select between two signals by parameter
##   ob_index_vector             - Select a data port by 1-based index
##   ob_pulse_generator          - Build a pulse source
##   ob_chirp                    - Build a linear swept sine source
##   ob_repeating_sequence       - Build a periodic piecewise-linear waveform source
##   ob_repeating_sequence_stair - Build a discrete repeating stair sequence source
##   ob_repeating_sequence_interpolated - Build a sampled repeating interpolated source
##   ob_digital_clock            - Build a sampled simulation-time clock source
##   ob_signal_generator         - Build a sine, square, or sawtooth waveform source
##   ob_counter_free_running     - Build a free-running N-bit discrete counter source
##   ob_counter_limited          - Build a wrap-around limited discrete counter source
##   ob_uniform_random_number    - Build a deterministic uniform random source
##   ob_random_number            - Build a deterministic Gaussian random source
##   ob_band_limited_white_noise - Build a band-limited white noise source
## Analysis
##   ob_linearize                - Linearize a continuous model
##   ob_import_control           - Import an optional Control package LTI system
##   ob_export_control           - Export an exact realization or a linearization
##   ob_findop                   - Find a steady-state operating point
##   ob_bode                     - Calculate frequency response and margins
##   ob_stepinfo                 - Measure sampled step-response characteristics
## C export
##   ob_codegen                  - Export the supported model subset as C99
## Examples
##   ob_example                  - Time--Gain--Scope diagram
##   ob_oscillator               - Harmonic oscillator
##   ob_tutorial                 - First-order lag from the user guide tutorial
##   ob_function_example         - Ordinary Octave Function block
##   ob_multioutput_example      - Function with several output ports
##   ob_input_example            - Integrator driven by an external input
##   ob_subsystem_example        - Oscillator with nested states
##   ob_linear_system_example    - Continuous second-order plant
##   ob_control_example          - Clamping, dead zone and switching
##   ob_conditional_example      - Enabled Unit Delay
##   ob_continuous_control_example - Continuously enabled integrator
##   ob_enabled_continuous_example - Sampled enable of a continuous state
##   ob_enabled_multirate_example - Enabled subsystem with inner clocks
##   ob_combined_control_example - Combined enable and trigger controls
##   ob_combined_continuous_example - Independent continuous guards
##   ob_multirate_example        - Sampled hold driving an integrator
##   ob_observer_feedback_example - RLC voltage control using estimated states
##   ob_zero_crossing_example    - Located switching event
##   ob_gated_outputs_example    - Enabled Outports with different source rates
##   ob_scalar_initial_example   - Scalar InitialOutput expansion
##   ob_staggered_enables_example - Independent enable events
##   ob_algebraic_example        - Feedback with an algebraic variable
##   ob_two_channel_controller_example - Two-channel controller demo with 1.1.0 blocks
## Example signal functions
##   ob_demo_function            - Damped sine Function block implementation
##   ob_demo_multi_function      - Function with independently shaped outputs
##   ob_combined_enable_wave     - Enable waveform for combined-control examples
##   ob_combined_trigger_wave    - Trigger waveform for combined-control examples
##
## Additional compatibility commands (opt-in)
##   add_param                    - Add custom user parameters to a loaded model or block.
##   addterms                     - Attach Ground/Terminator blocks to unconnected ports.
##   attachConfigSet              - Attach a Simulink.ConfigSet to a loaded model.
##   batchsim                     - Execute simulations and return a Simulink.Simulation.Job-compatible struct.
##   bdIsDirty                    - Return true if a loaded block diagram has unsaved edits.
##   bdIsLibrary                  - Return true if a loaded block diagram is a Library.
##   bdIsSubsystem                - Return true if a loaded block diagram is a Subsystem diagram.
##   bdroot                       - Return the root block diagram name for a path, handle, or gcs.
##   delete_param                 - Delete custom user parameters from a loaded model or block.
##   detachConfigSet              - Detach an inactive Simulink.ConfigSet from a loaded model.
##   dlinmod                      - Extract discrete-time state-space linearization of a loaded model.
##   findop                       - Find an operating point struct of a loaded model.
##   gcb                          - Return the path of the current block.
##   gcbh                         - Return the numeric handle of the current block (-1 if none).
##   gcs                          - Return the path of the current system.
##   getActiveConfigSet           - Return the active Simulink.ConfigSet of a loaded model.
##   getConfigSet                 - Return a named Simulink.ConfigSet attached to a loaded model.
##   getConfigSets                - List names of all Simulink.ConfigSets attached to a loaded model.
##   getSimulationJobs            - Return all batchsim jobs recorded in this session.
##   getSimulinkBlockHandle       - Return numeric handle(s) for block or diagram path(s).
##   getfullname                  - Convert a Simulink handle or path to a full block path.
##   isSimulinkStarted            - Return true when the Simulink compatibility session is active.
##   linmod                       - Linearize a loaded Simulink model around an operating point.
##   parsim                       - Run multiple simulations specified by an array of Simulink.SimulationInput objects.
##   replace_block                - Replace matching blocks in a system while preserving connections.
##   setActiveConfigSet           - Activate an attached Simulink.ConfigSet on a loaded model.
##   slCharacterEncoding          - Get or set the session character encoding (default UTF-8).
##   slIsFileChangedOnDisk        - Return true if a loaded model file changed on disk.
##   Simulation                   - Create a steppable simulation controller
##   slbuild                      - Pre-compile the C99 accelerated simulation target for a model.
##   sldiagnostics                - Collect block counts, sample times, algebraic loops, and timing diagnostics.
##   sltrace                      - Trace upstream and/or downstream connected blocks in a loaded model.
##   start_simulink               - Start the Simulink compatibility session.
##   trim                         - Find a steady-state operating point (x, u, y, dx) of a loaded model.
##
## Design data and analysis (opt-in)
##   find_mdlrefs                - List the top model for a standalone diagram
##   fixdt                       - Describe numeric types and fixed-point scaling
##   libinfo                     - Query standalone diagrams without library links
##   linearize                   - Return continuous state-space matrices
##   modeladvisor                - Check algebraic loops and empty diagrams
##   sldiscmdl                   - Compute zero-order hold state-space matrices
##   slexpr                      - Wrap expression text for model parameters
##
## Source checkout: ob_setup ().  Installed package: pkg load octave-blocks.
## See INDEX for categories and doc/README.md for the documentation index.
