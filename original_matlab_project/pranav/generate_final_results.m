%% FINAL RESULTS GENERATOR
% Four-Core Predictive Thermal Management Controller
% Uses the identical-workload-spike comparison results.

clear; clc; close all;

%% 1. Load comparison results
if ~isfile('spike_controller_comparison.mat')
    error(['Comparison file not found. Run ', ...
        'compare_spike_controllers.m first.']);
end

data = load('spike_controller_comparison.mat');

results = data.results;
open_loop = data.open_loop;
reactive = data.reactive;
predictive = data.predictive;

time = open_loop.time(:);

%% 2. Validate comparison dimensions
assert(isequal(time, reactive.time(:)), ...
    'Reactive-controller time vector does not match.');

assert(isequal(time, predictive.time(:)), ...
    'MPC time vector does not match.');

assert(isequal(size(open_loop.T),size(reactive.T)), ...
    'Temperature dimensions differ between controllers.');

assert(isequal(size(open_loop.T),size(predictive.T)), ...
    'Temperature dimensions differ between controllers.');

%% 3. Calculate maximum temperature and total power
maxT_open = max(open_loop.T,[],2);
maxT_reactive = max(reactive.T,[],2);
maxT_mpc = max(predictive.T,[],2);

P_open = sum(open_loop.power_total,2);
P_reactive = sum(reactive.power_total,2);
P_mpc = sum(predictive.power_total,2);

%% 4. Figure 1: Maximum temperature comparison
fig1 = figure('Name','Maximum Temperature Comparison');

plot(time,maxT_open,'LineWidth',1.7);
hold on;
plot(time,maxT_reactive,'LineWidth',1.7);
plot(time,maxT_mpc,'LineWidth',1.7);

yline(85,'r--','85 deg C limit','LineWidth',1.4);
xline(40,'k:','Spike starts');
xline(50,'k:','Spike ends');

xlabel('Time (s)');
ylabel('Maximum core temperature (deg C)');
title('Thermal Performance Under Identical Workload Spike');

legend('Open-loop DVFS','Reactive control','Predictive MPC', ...
    'Thermal limit','Spike starts','Spike ends', ...
    'Location','best');

grid on;
saveas(fig1,'final_temperature_comparison.png');

%% 5. Figure 2: Total power comparison
fig2 = figure('Name','Total Power Comparison');

plot(time,P_open,'LineWidth',1.7);
hold on;
plot(time,P_reactive,'LineWidth',1.7);
plot(time,P_mpc,'LineWidth',1.7);

xlabel('Time (s)');
ylabel('Total processor power (W)');
title('Power Consumption Under Identical Workload Spike');

legend('Open-loop DVFS','Reactive control','Predictive MPC', ...
    'Location','best');

grid on;
saveas(fig2,'final_power_comparison.png');

%% 6. Figure 3: Maximum temperature summary
fig3 = figure('Name','Maximum Temperature Summary');

bar(results.MaxTemperature_C);

xticks(1:height(results));
xticklabels(results.Controller);
xtickangle(15);

ylabel('Maximum temperature (deg C)');
title('Peak Temperature by Controller');
grid on;

saveas(fig3,'final_peak_temperature.png');

%% 7. Figure 4: Average power summary
fig4 = figure('Name','Average Power Summary');

bar(results.AverageTotalPower_W);

xticks(1:height(results));
xticklabels(results.Controller);
xtickangle(15);

ylabel('Average total power (W)');
title('Average Power by Controller');
grid on;

saveas(fig4,'final_average_power.png');

%% 8. Calculate additional metrics
names = string(results.Controller);
n = height(results);

peak_temperature = zeros(n,1);
mean_temperature = zeros(n,1);
average_power = zeros(n,1);
energy_joules = zeros(n,1);
temperature_violation_pct = zeros(n,1);
throughput_proxy = zeros(n,1);

controllers = {open_loop,reactive,predictive};

for i = 1:n
    D = controllers{i};

    peak_temperature(i) = max(D.T(:));
    mean_temperature(i) = mean(D.T(:));

    total_power = sum(D.power_total,2);
    average_power(i) = mean(total_power);
    energy_joules(i) = trapz(time,total_power);

    temperature_violation_pct(i) = ...
        100*mean(D.T(:)>85);

    % Performance proxy, not measured application throughput
    if isfield(D,'workload') && isfield(D,'frequency')
        throughput_proxy(i) = ...
            trapz(time,sum(D.workload.*D.frequency,2));
    else
        throughput_proxy(i) = NaN;
    end
end

%% 9. Create final report table
final_results = table(names,peak_temperature,mean_temperature, ...
    average_power,energy_joules,temperature_violation_pct, ...
    throughput_proxy, ...
    'VariableNames',{'Controller','PeakTemperature_C', ...
    'MeanTemperature_C','AverageTotalPower_W','Energy_J', ...
    'ViolationSamples_pct','ThroughputProxy'});

fprintf('\n========================================\n');
fprintf(' FINAL THERMAL MANAGEMENT RESULTS\n');
fprintf('========================================\n');

disp(final_results);

%% 10. Save report files
writetable(final_results,'final_controller_results.csv');

save('final_controller_results.mat', ...
    'final_results','time','maxT_open','maxT_reactive', ...
    'maxT_mpc','P_open','P_reactive','P_mpc');

fprintf('\nFinal results generated successfully.\n');
fprintf('Saved files:\n');
fprintf('  final_controller_results.csv\n');
fprintf('  final_controller_results.mat\n');
fprintf('  final_temperature_comparison.png\n');
fprintf('  final_power_comparison.png\n');
fprintf('  final_peak_temperature.png\n');
fprintf('  final_average_power.png\n');

fprintf('\nAll report figures use the identical workload-spike test.\n');
fprintf(['The throughput metric is only a proxy; it is not ', ...
    'measured processor performance.\n']);