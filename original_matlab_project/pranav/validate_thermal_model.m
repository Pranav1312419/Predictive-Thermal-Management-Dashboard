clear; clc; close all;

%% Load model parameters and simulation results
run('parameters.m');
data = load('integrated_plant_data.mat');

T = data.T;
P = data.power_total;
time = data.time(:);

Cth = 0.5;
Gambient = 0.08;
Gcoupling = 0.015;

%% Test 1: Initial temperature
initial_error = max(abs(T(1,:) - T_initial(:)'));

fprintf('\n===== THERMAL MODEL VALIDATION =====\n');
fprintf('Initial temperature error: %.8f deg C\n', initial_error);

assert(initial_error < 1e-6, ...
    'Initial temperatures do not match the configured values.');

fprintf('Initial temperature test: PASS\n');

%% Test 2: Temperature values are physically plausible
assert(all(T(:) > -50 & T(:) < 200), ...
    'Temperature outside broad plausibility bounds.');

fprintf('Broad temperature plausibility test: PASS\n');

%% Test 3: Estimate temperature rate of change
dt = diff(time);
dTdt = diff(T,1,1) ./ dt;

fprintf('Maximum absolute temperature rate: %.4f deg C/s\n', ...
    max(abs(dTdt(:))));

%% Test 4: Check the thermal model energy balance
% Expected model:
% Cth*dT_i/dt = P_i - Gambient*(T_i - Tambient)
%               + heat exchanged with neighboring cores

Tmid = T(1:end-1,:);
Pmid = P(1:end-1,:);
estimated_dTdt = zeros(size(Tmid));

for k = 1:length(time)-1
    for i = 1:4

        coupling = 0;

        for j = 1:4
            if abs(i-j) == 1
                coupling = coupling + ...
                    Gcoupling*(Tmid(k,j)-Tmid(k,i));
            end
        end

        estimated_dTdt(k,i) = ...
            (Pmid(k,i) ...
            - Gambient*(Tmid(k,i)-T_ambient) ...
            + coupling)/Cth;
    end
end

% Compare measured slope with the slope predicted by the model.
slope_error = dTdt - estimated_dTdt;

fprintf('Mean absolute thermal-model slope error: %.6f deg C/s\n', ...
    mean(abs(slope_error(:))));

%% Plot measured and model-predicted temperature slope for Core 1
figure;

plot(time(1:end-1), dTdt(:,1), 'b', 'LineWidth', 1.5);
hold on;
plot(time(1:end-1), estimated_dTdt(:,1), '--r', 'LineWidth', 1.5);

xlabel('Time (s)');
ylabel('Temperature rate (deg C/s)');
title('Thermal Model Check - Core 1');
legend('Simulated slope','Model-predicted slope','Location','best');
grid on;

%% Plot core temperatures
figure;

plot(time,T,'LineWidth',1.5);
hold on;
yline(T_max,'--r','Maximum temperature limit');

xlabel('Time (s)');
ylabel('Temperature (deg C)');
title('Four-Core Thermal Response');
legend('Core 1','Core 2','Core 3','Core 4','Temperature limit', ...
    'Location','best');
grid on;

fprintf('\nThermal behavior plots generated.\n');
fprintf('Validation script completed.\n');