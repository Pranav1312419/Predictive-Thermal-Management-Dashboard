%% Step 5: Dynamic Voltage and Frequency Scaling (DVFS)
% Preliminary workload-based operating-point selection.
% This version is NOT yet a thermal feedback controller.

clear;
clc;
close all;

%% Load simulation parameters
run('parameters.m');

%% Load workload data
data = load('workload_data.mat');

time = data.time;
workload = data.workload;

%% Initialize frequency and voltage matrices
num_samples = length(time);

frequency = zeros(num_samples, N);
voltage = zeros(num_samples, N);

%% Select frequency and voltage based on workload
for k = 1:num_samples

    for i = 1:N

        activity = workload(k,i);

        if activity <= 0.25
            level = 1;
        elseif activity <= 0.45
            level = 2;
        elseif activity <= 0.60
            level = 3;
        elseif activity <= 0.75
            level = 4;
        elseif activity <= 0.90
            level = 5;
        else
            level = 6;
        end

        frequency(k,i) = frequency_levels(level);
        voltage(k,i) = voltage_levels(level);

    end

end

%% Plot frequency variation
figure;

stairs(time, frequency(:,1), 'LineWidth', 1.5);
hold on;
stairs(time, frequency(:,2), 'LineWidth', 1.5);
stairs(time, frequency(:,3), 'LineWidth', 1.5);
stairs(time, frequency(:,4), 'LineWidth', 1.5);

xlabel('Time (seconds)');
ylabel('Frequency (GHz)');
title('DVFS: Frequency Selection for Four Cores');

legend('Core 1','Core 2','Core 3','Core 4', ...
       'Location','best');

grid on;

%% Plot voltage variation
figure;

stairs(time, voltage(:,1), 'LineWidth', 1.5);
hold on;
stairs(time, voltage(:,2), 'LineWidth', 1.5);
stairs(time, voltage(:,3), 'LineWidth', 1.5);
stairs(time, voltage(:,4), 'LineWidth', 1.5);

xlabel('Time (seconds)');
ylabel('Voltage (V)');
title('DVFS: Voltage Selection for Four Cores');

legend('Core 1','Core 2','Core 3','Core 4', ...
       'Location','best');

grid on;

%% Display operating-point ranges
fprintf('DVFS model completed successfully.\n');

fprintf('Minimum frequency: %.1f GHz\n', min(frequency(:)));
fprintf('Maximum frequency: %.1f GHz\n', max(frequency(:)));

fprintf('Minimum voltage: %.2f V\n', min(voltage(:)));
fprintf('Maximum voltage: %.2f V\n', max(voltage(:)));

%% Save DVFS data for later integration
save('dvfs_data.mat', ...
     'time','workload','frequency','voltage');

fprintf('Saved results as dvfs_data.mat\n');