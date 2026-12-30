%% MPC Sudden Workload Spike Test
clear; clc; close all;

%% Step 1: Load original workload and preserve it
original = load('workload_data.mat');

original_time = original.time(:);
original_workload = original.workload;

time = original_time;
workload = original_workload;

%% Step 2: Create a workload spike
spike_workload = original_workload;

spike_indices = time >= 40 & time < 50;
spike_workload(spike_indices,:) = 1.0;

fprintf('\n===== MPC WORKLOAD SPIKE TEST =====\n');
fprintf('Spike duration: 10 seconds\n');
fprintf('Affected cores: %d\n', size(spike_workload,2));
fprintf('Spike samples: %d\n', sum(spike_indices));

%% Step 3: Save the temporary workload
time = original_time;
workload = spike_workload;

save('workload_data.mat','time','workload');

%% Step 4: Run the MPC controller
try
    fprintf('\nRunning MPC with workload spike...\n');

    run('mpc_controller.m');

    % Preserve the spike-test output separately
    copyfile('mpc_results.mat','mpc_spike_results.mat');

    fprintf('\nMPC spike simulation completed successfully.\n');

catch ME
    % Restore original workload even if simulation fails
    time = original_time;
    workload = original_workload;
    save('workload_data.mat','time','workload');

    rethrow(ME);
end

%% Step 5: Restore original workload
time = original_time;
workload = original_workload;

save('workload_data.mat','time','workload');

%% Step 6: Load and analyze spike-test results
results = load('mpc_spike_results.mat');

T_spike = results.T;
freq_spike = results.frequency;
power_spike = results.power_total;

max_temperature = max(T_spike(:));
temperature_violations = sum(T_spike(:) > T_max);

fprintf('\n===== SPIKE TEST RESULTS =====\n');
fprintf('Maximum temperature: %.2f deg C\n', max_temperature);
fprintf('Mean temperature: %.2f deg C\n', mean(T_spike(:)));
fprintf('Temperature samples above limit: %d\n', ...
    temperature_violations);
fprintf('Average total power: %.3f W\n', ...
    mean(sum(power_spike,2)));

%% Step 7: Plot temperature response
figure;

plot(time,T_spike,'LineWidth',1.5);
hold on;

yline(T_max,'r--','Thermal limit');
xline(40,'k:','Spike starts');
xline(50,'k:','Spike ends');

xlabel('Time (seconds)');
ylabel('Temperature (deg C)');
title('MPC Response to Sudden Workload Spike');

legend('Core 1','Core 2','Core 3','Core 4', ...
    'Thermal limit','Spike starts','Spike ends', ...
    'Location','best');

grid on;

%% Step 8: Plot frequency response
figure;

stairs(time,freq_spike,'LineWidth',1.5);
hold on;

xline(40,'k:','Spike starts');
xline(50,'k:','Spike ends');

xlabel('Time (seconds)');
ylabel('Frequency (GHz)');
title('MPC Frequency Response During Workload Spike');

legend('Core 1','Core 2','Core 3','Core 4', ...
    'Spike starts','Spike ends','Location','best');

grid on;

%% Step 9: Confirm completion
fprintf('\nOriginal workload file restored.\n');
fprintf('Spike results saved to mpc_spike_results.mat\n');
fprintf('MPC spike test finished.\n');
