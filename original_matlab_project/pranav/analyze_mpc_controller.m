clear; clc; close all;

%% Load MPC results
data = load('mpc_results.mat');

time = data.time(:);
T = data.T;
frequency = data.frequency;
power = data.power_total;

%% Calculate performance metrics
max_temperature = max(T(:));
mean_temperature = mean(T(:));
temperature_margin = 85 - max_temperature;

total_power = sum(power, 2);
average_power = mean(total_power);
energy_consumed = trapz(time, total_power);

% Frequency-weighted workload: a throughput proxy, not measured performance.
if isfield(data, 'workload')
    workload = data.workload;
else
    error(['mpc_results.mat does not contain workload. ', ...
        'Check the save statement in mpc_controller.m.']);
end

throughput_proxy = trapz(time, sum(workload .* frequency, 2));

%% Calculate how often each frequency is used
frequency_levels = [0.8 1.0 1.2 1.5 1.8 2.0];
frequency_usage = zeros(size(frequency_levels));

for k = 1:length(frequency_levels)
    frequency_usage(k) = ...
        100 * mean(abs(frequency(:) - frequency_levels(k)) < 1e-8);
end

%% Display metrics
fprintf('\n===== MPC PERFORMANCE ANALYSIS =====\n');
fprintf('Maximum temperature:       %.2f deg C\n', max_temperature);
fprintf('Mean temperature:          %.2f deg C\n', mean_temperature);
fprintf('Margin below 85 deg C:     %.2f deg C\n', temperature_margin);
fprintf('Samples above 85 deg C:    %d\n', sum(T(:) > 85));
fprintf('Average total power:       %.3f W\n', average_power);
fprintf('Total energy:              %.3f J\n', energy_consumed);
fprintf('Throughput proxy:          %.3f GHz-workload units\n', ...
    throughput_proxy);

fprintf('\nFrequency usage across all cores and time:\n');
for k = 1:length(frequency_levels)
    fprintf('%.1f GHz: %.2f%%\n', ...
        frequency_levels(k), frequency_usage(k));
end

%% Plot frequency-level usage
figure;
bar(frequency_levels, frequency_usage);
xlabel('Frequency (GHz)');
ylabel('Usage (%)');
title('MPC Frequency-Level Utilization');
grid on;

fprintf('\nMPC performance analysis complete.\n');