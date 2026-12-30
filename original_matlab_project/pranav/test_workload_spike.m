clear; clc; close all;

%% Load parameters and existing MPC results
run('parameters.m');
data = load('mpc_results.mat');

time = data.time(:);
T = data.T;
frequency = data.frequency;

%% Identify the maximum temperature at each time
max_temp = max(T, [], 2);

%% Find the temperature peak and its time
[peak_temp, peak_index] = max(max_temp);
peak_time = time(peak_index);

%% Find the first temperature-limit violation
violation_index = find(max_temp > T_max, 1, 'first');

fprintf('\n===== MPC WORKLOAD-STRESS CHECK =====\n');
fprintf('Peak temperature: %.2f deg C\n', peak_temp);
fprintf('Peak temperature time: %.2f seconds\n', peak_time);

if isempty(violation_index)
    fprintf('Temperature limit violations: NONE\n');
else
    fprintf('First limit violation: %.2f seconds\n', ...
        time(violation_index));
end

%% Plot 1: Temperature response
figure;
plot(time, T, 'LineWidth', 1.5);
hold on;
yline(T_max, '--r', '85 deg C limit');

xlabel('Time (s)');
ylabel('Temperature (deg C)');
title('MPC Temperature Response During Simulated Workload');
legend('Core 1','Core 2','Core 3','Core 4','Temperature limit', ...
    'Location','best');
grid on;

%% Plot 2: Frequency response
figure;
plot(time, frequency, 'LineWidth', 1.5);

xlabel('Time (s)');
ylabel('Frequency (GHz)');
title('MPC Frequency Decisions Across Four Cores');
legend('Core 1','Core 2','Core 3','Core 4', ...
    'Location','best');
grid on;

fprintf('\nStress-check plots generated.\n');
fprintf(['Note: this examines the existing workload scenario; ', ...
    'it does not yet inject a new workload spike.\n']);