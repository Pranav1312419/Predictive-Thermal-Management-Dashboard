%% Compare Controllers Under Identical Workload Spike
clear; clc; close all;

%% Back up original files
backup_dir = 'spike_test_backup';

if ~exist(backup_dir,'dir')
    mkdir(backup_dir);
end

copyfile('workload_data.mat', ...
    fullfile(backup_dir,'workload_data.mat'),'f');
copyfile('integrated_plant_data.mat', ...
    fullfile(backup_dir,'integrated_plant_data.mat'),'f');
copyfile('reactive_results.mat', ...
    fullfile(backup_dir,'reactive_results.mat'),'f');
copyfile('mpc_results.mat', ...
    fullfile(backup_dir,'mpc_results.mat'),'f');

%% Create workload spike
original = load(fullfile(backup_dir,'workload_data.mat'));

time = original.time(:);
workload = original.workload;

spike_indices = time >= 40 & time < 50;
workload(spike_indices,:) = 1;

save('workload_data.mat','time','workload');

%% Run each controller in an isolated function
try
    fprintf('\nRunning open-loop DVFS...\n');
    open_loop = run_open_loop();

    fprintf('\nRunning reactive controller...\n');
    reactive = run_reactive();

    fprintf('\nRunning predictive MPC...\n');
    predictive = run_mpc();

catch ME
    restore_files(backup_dir);
    rethrow(ME);
end

%% Restore original workload and simulation results
restore_files(backup_dir);

%% Compare results
datasets = {open_loop,reactive,predictive};
names = ["Open-loop DVFS";"Reactive control";"Predictive MPC"];

max_temp = zeros(3,1);
mean_temp = zeros(3,1);
avg_power = zeros(3,1);
energy = zeros(3,1);
violation_pct = zeros(3,1);

for i = 1:3
    D = datasets{i};

    max_temp(i) = max(D.T(:));
    mean_temp(i) = mean(D.T(:));
    avg_power(i) = mean(sum(D.power_total,2));
    energy(i) = trapz(time,sum(D.power_total,2));
    violation_pct(i) = 100*mean(D.T(:)>85);
end

results = table(names,max_temp,mean_temp,avg_power,energy, ...
    violation_pct,'VariableNames', ...
    {'Controller','MaxTemperature_C','MeanTemperature_C', ...
    'AverageTotalPower_W','TotalEnergy_J','ViolationSamples_pct'});

disp('===== WORKLOAD SPIKE COMPARISON =====');
disp(results);

%% Temperature graph
figure;
plot(time,max(open_loop.T,[],2),'LineWidth',1.5);
hold on;
plot(time,max(reactive.T,[],2),'LineWidth',1.5);
plot(time,max(predictive.T,[],2),'LineWidth',1.5);
yline(85,'r--','85 deg C limit');
xline(40,'k:','Spike starts');
xline(50,'k:','Spike ends');

xlabel('Time (s)');
ylabel('Maximum core temperature (deg C)');
title('Controller Comparison Under Workload Spike');
legend('Open-loop DVFS','Reactive control','Predictive MPC', ...
    'Temperature limit','Spike starts','Spike ends','Location','best');
grid on;

%% Power graph
figure;
plot(time,sum(open_loop.power_total,2),'LineWidth',1.5);
hold on;
plot(time,sum(reactive.power_total,2),'LineWidth',1.5);
plot(time,sum(predictive.power_total,2),'LineWidth',1.5);
xlabel('Time (s)');
ylabel('Total power (W)');
title('Power Comparison Under Workload Spike');
legend('Open-loop DVFS','Reactive control','Predictive MPC', ...
    'Location','best');
grid on;

writetable(results,'spike_controller_comparison.csv');
save('spike_controller_comparison.mat', ...
    'results','open_loop','reactive','predictive');

fprintf('\nComparison completed. Original files restored.\n');

%% Local functions: each controller gets its own workspace
function D = run_open_loop()
    run('integrated_plant.m');
    D = load('integrated_plant_data.mat');
end

function D = run_reactive()
    run('reactive_controller.m');
    D = load('reactive_results.mat');
end

function D = run_mpc()
    run('mpc_controller.m');
    D = load('mpc_results.mat');
end

function restore_files(folder)
    copyfile(fullfile(folder,'workload_data.mat'), ...
        'workload_data.mat','f');
    copyfile(fullfile(folder,'integrated_plant_data.mat'), ...
        'integrated_plant_data.mat','f');
    copyfile(fullfile(folder,'reactive_results.mat'), ...
        'reactive_results.mat','f');
    copyfile(fullfile(folder,'mpc_results.mat'), ...
        'mpc_results.mat','f');
end