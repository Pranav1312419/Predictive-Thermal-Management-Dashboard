%% Step 3: Four-Core Processor Power Model

clear;
clc;
close all;

%% Load simulation parameters
run('parameters.m');

%% Load generated workload
data = load('workload_data.mat');

time = data.time;
workload = data.workload;

%% Define operating frequency and voltage
% These are initial simulation assumptions.
% Each row corresponds to one core.

frequency = [1.5 1.5 1.5 1.5];  % GHz
voltage = [0.90 0.90 0.90 0.90]; % Volts

%% Define effective capacitance parameters
% Illustrative values, not real CPU specifications.
% Units: nanofarads

Ceff = [0.8 0.8 0.8 0.8];

%% Define leakage power
% Illustrative constant leakage-power approximation.
% Units: watts

P_leak = [0.15 0.15 0.15 0.15];

%% Calculate dynamic power
% GHz * nF * V^2 = watts

power_dynamic = workload .* ...
    (Ceff .* (voltage.^2) .* frequency);

%% Calculate total power
% Matrix size: number of time samples x 4 cores

power_total = power_dynamic + P_leak;

%% Plot power consumption
figure;

plot(time, power_total(:,1), 'LineWidth', 1.5);
hold on;
plot(time, power_total(:,2), 'LineWidth', 1.5);
plot(time, power_total(:,3), 'LineWidth', 1.5);
plot(time, power_total(:,4), 'LineWidth', 1.5);

xlabel('Time (seconds)');
ylabel('Power (W)');
title('Power Consumption of Four Processor Cores');

legend('Core 1', 'Core 2', 'Core 3', 'Core 4', ...
    'Location', 'best');

grid on;

%% Calculate average power for each core
average_power = mean(power_total, 1);

disp('Average power consumption (W):');
disp(average_power);

%% Save results for the thermal model
save('power_data.mat', ...
    'time', 'workload', 'frequency', 'voltage', ...
    'power_dynamic', 'power_total', 'average_power');

fprintf('Power model completed successfully.\n');
fprintf('Saved results as power_data.mat\n');