%% Step 10: Compare Thermal Management Strategies
% Compares:
% 1. No thermal feedback: integrated plant
% 2. Reactive temperature controller
% 3. Predictive MPC controller

clear;
clc;
close all;

%% Load simulation results
baseline = load('integrated_plant_data.mat');
reactive = load('reactive_results.mat');
mpc = load('mpc_results.mat');

%% Verify that all simulations use the same time vector
time = baseline.time;

assert(isequal(time, reactive.time), ...
    'Time vectors differ between baseline and reactive results.');

assert(isequal(time, mpc.time), ...
    'Time vectors differ between baseline and MPC results.');

%% Organize results
T_baseline = baseline.T;
T_reactive = reactive.T;
T_mpc = mpc.T;

P_baseline = baseline.power_total;
P_reactive = reactive.power_total;
P_mpc = mpc.power_total;

W = baseline.workload;

%% Calculate temperature metrics
max_temp = [max(T_baseline(:)), ...
            max(T_reactive(:)), ...
            max(T_mpc(:))];

mean_temp = [mean(T_baseline(:)), ...
             mean(T_reactive(:)), ...
             mean(T_mpc(:))];

%% Calculate thermal violation metrics
% A violation means temperature exceeds the assumed T_max.

violation_percent = [ ...
    100*mean(T_baseline(:) > 85), ...
    100*mean(T_reactive(:) > 85), ...
    100*mean(T_mpc(:) > 85)];

% Duration during which at least one core exceeds the limit.
% Sampling-based approximation.

violation_duration = [ ...
    sum(any(T_baseline > 85,2))*mean(diff(time)), ...
    sum(any(T_reactive > 85,2))*mean(diff(time)), ...
    sum(any(T_mpc > 85,2))*mean(diff(time))];

%% Calculate power and energy
total_power_baseline = sum(P_baseline,2);
total_power_reactive = sum(P_reactive,2);
total_power_mpc = sum(P_mpc,2);

average_power = [ ...
    mean(total_power_baseline), ...
    mean(total_power_reactive), ...
    mean(total_power_mpc)];

energy = [ ...
    trapz(time,total_power_baseline), ...
    trapz(time,total_power_reactive), ...
    trapz(time,total_power_mpc)];

%% Calculate a normalized throughput proxy
% This is a simplified proxy, not measured CPU throughput.
% Assumes throughput is proportional to workload times frequency.

throughput_baseline = trapz(time, ...
    sum(W .* baseline.frequency,2));

throughput_reactive = trapz(time, ...
    sum(W .* reactive.frequency,2));

throughput_mpc = trapz(time, ...
    sum(W .* mpc.frequency,2));

max_possible_throughput = trapz(time, ...
    sum(W .* max(baseline.frequency(:)),2));

throughput_percent = 100 * [ ...
    throughput_baseline, ...
    throughput_reactive, ...
    throughput_mpc] / max_possible_throughput;

%% Print comparison table
strategy = ["No control"; "Reactive"; "Predictive MPC"];

results = table(strategy, max_temp', mean_temp', ...
    violation_percent', violation_duration', ...
    average_power', energy', throughput_percent', ...
    'VariableNames', { ...
    'Strategy', ...
    'MaxTemperature_C', ...
    'MeanTemperature_C', ...
    'ViolationSamples_pct', ...
    'ViolationDuration_s', ...
    'MeanTotalPower_W', ...
    'Energy_J', ...
    'ThroughputProxy_pct'});

disp(' ');
disp('===== CONTROLLER COMPARISON =====');
disp(results);

%% Plot 1: Maximum temperature over time
figure;

plot(time,max(T_baseline,[],2),'LineWidth',1.5);
hold on;
plot(time,max(T_reactive,[],2),'LineWidth',1.5);
plot(time,max(T_mpc,[],2),'LineWidth',1.5);
yline(85,'r--','Temperature limit','LineWidth',1.5);

xlabel('Time (seconds)');
ylabel('Maximum core temperature (deg C)');
title('Maximum Temperature Comparison');

legend('No control','Reactive','Predictive MPC', ...
    'Thermal limit','Location','best');

grid on;

%% Plot 2: Total power consumption
figure;

plot(time,total_power_baseline,'LineWidth',1.5);
hold on;
plot(time,total_power_reactive,'LineWidth',1.5);
plot(time,total_power_mpc,'LineWidth',1.5);

xlabel('Time (seconds)');
ylabel('Total power (W)');
title('Total Power Comparison');

legend('No control','Reactive','Predictive MPC', ...
    'Location','best');

grid on;

%% Plot 3: Maximum temperature by strategy
figure;

bar(max_temp);

set(gca,'XTickLabel', ...
    {'No control','Reactive','Predictive MPC'});

ylabel('Maximum temperature (deg C)');
title('Maximum Temperature by Strategy');

grid on;

%% Save numerical comparison
writetable(results,'controller_comparison.csv');
save('controller_comparison.mat','results');

fprintf('\nComparison completed successfully.\n');
fprintf('Saved controller_comparison.csv\n');
fprintf('Saved controller_comparison.mat\n');