function reference_ob_control_matlab (file)
% Generate independent R2026b-compatible Simulink traces without a Control
% System Toolbox dependency. Use a new destination outside the source tree.
if isfile(file), error('Choose an unused reference file'); end
release = version;
dt = 0.005;
t = (0:dt:2)';
A = [-2 1; -1 -3]; B = [1 0.2; -0.5 2];
C = [1 0; 0.25 1]; D = [0.1 0; 0 -0.2];
x0 = [0.5; -0.25]; u = [1; -0.5];
Ts = 0.05;
aug = [A B; zeros(2,4)];
zoh = expm(aug*Ts);
Ad = zoh(1:2,1:2); Bd = zoh(1:2,3:4);
yc = zeros(numel(t),2); yd = yc;
for k = 1:numel(t)
    xc = expm(aug*t(k))*[x0;u];
    xd = zoh^floor((k-1)/round(Ts/dt))*[x0;u];
    yc(k,:) = (C*xc(1:2)+D*u)';
    yd(k,:) = (C*xd(1:2)+D*u)';
end
% Independent model construction checks sample hits, feedthrough and state
% ordering. Use literal block parameters to avoid the base workspace.
continuous = trace_block('Continuous/State-Space', u, dt, t, ...
    'A',mat2str(A,17),'B',mat2str(B,17),'C',mat2str(C,17), ...
    'D',mat2str(D,17),'X0',mat2str(x0,17));
discrete = trace_block('Discrete/Discrete State-Space', u, dt, t, ...
    'A',mat2str(Ad,17),'B',mat2str(Bd,17),'C',mat2str(C,17), ...
    'D',mat2str(D,17),'X0',mat2str(x0,17),'SampleTime',num2str(Ts,17));
transfer = trace_block('Continuous/Transfer Fcn', 1, dt, t, ...
    'Numerator','[2 1]','Denominator','[1 3 2]');
assert(max(abs(continuous(:)-yc(:))) < 1e-8);
assert(max(abs(discrete(:)-yd(:))) < 1e-11);
save(file,'release','A','B','C','D','Ad','Bd','Ts','t','x0','u', ...
    'yc','yd','continuous','discrete','transfer','-v7');
fprintf('Generated MATLAB %s references for %d output times\n',release,numel(t));
end

function y = trace_block (kind, u, dt, t, varargin)
[~,name] = fileparts(tempname);
name = matlab.lang.makeValidName(['ob_' name]);
new_system(name);
cleanup = onCleanup(@() close_system(name,0)); %#ok<NASGU>
add_block('simulink/Sources/Constant',[name '/u'],'Value',mat2str(u,17), ...
    'VectorParams1D','on','SampleTime','0');
add_block(['simulink/' kind],[name '/plant'],varargin{:});
add_block('simulink/Sinks/To Workspace',[name '/y'], ...
    'VariableName','trace','SaveFormat','Structure With Time','SampleTime',num2str(dt,17));
add_line(name,'u/1','plant/1');
add_line(name,'plant/1','y/1');
out = sim(name,'SolverType','Fixed-step','Solver','ode4', ...
    'FixedStep',num2str(dt,17),'StopTime',num2str(t(end),17), ...
    'ReturnWorkspaceOutputs','on');
data = out.get('trace');
assert(numel(data.time)==numel(t) && max(abs(data.time(:)-t)) < 1e-12);
y = reshape(data.signals.values,numel(t),[]);
end
