%% Step 6: Integrated Four-Core Processor Plant
% Integrates workload, DVFS, power, and thermal dynamics.
% The DVFS policy is workload-based, not predictive yet.

clear;
clc;
close all;

%% Load simulation parameters
run('parameters.m');

%% Load workload data
data = load('workload_data.mat');

time = data.time;
workload = data.workload;

num_samples = length(time);

%% Define thermal parameters
% Illustrative parameters, not calibrated CPU specifications.

Cth = [0.5; 0.5; 0.5; 0.5];       % J/K
Gambient = [0.08; 0.08; 0.08; 0.08]; % W/K
Gcoupling = 0.015;                 % W/K

Ceff = [0.8 0.8 0.8 0.8];         % nF
P_leak = [0.15 0.15 0.15 0.15];   % W

%% Initialize operating-point matrices
frequency = zeros(num_samples, N);
voltage = zeros(num_samples, N);

%% Workload-based DVFS policy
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

%% Calculate dynamic and total power
% GHz * nF * V^2 = W

power_dynamic = workload .* ...
    (Ceff .* voltage.^2 .* frequency);

power_total = power_dynamic + P_leak;

%% Initialize temperature matrix
T = zeros(num_samples, N);
T(1,:) = T_initial';

%% Simulate coupled thermal dynamics
for k = 1:num_samples-1

    current_T = T(k,:)';
    current_P = power_total(k,:)';

    % Heat dissipated to ambient
    heat_loss = Gambient .* (current_T - T_ambient);

    % Heat exchanged between adjacent cores
    heat_coupling = zeros(N,1);

    for i = 1:N
        for j = 1:N

            if abs(i-j) == 1
                heat_coupling(i) = heat_coupling(i) + ...
                    Gcoupling * (current_T(j)-current_T(i));
            end

        end
    end

    % Thermal state equation
    dTdt = (current_P - heat_loss + heat_coupling) ./ Cth;

    % Forward Euler integration
    T(k+1,:) = (current_T + Ts*dTdt)';

end

%% Calculate summary metrics
max_temperature = max(T,[],1);
average_temperature = mean(T,1);
average_power = mean(power_total,1);
total_energy = sum(power_total,1) * Ts;

%% Plot 1: Core temperatures
figure;

plot(time,T(:,1),'LineWidth',1.5);
hold on;
plot(time,T(:,2),'LineWidth',1.5);
plot(time,T(:,3),'LineWidth',1.5);
plot(time,T(:,4),'LineWidth',1.5);

yline(T_max,'r--','Thermal limit','LineWidth',1.5);

xlabel('Time (seconds)');
ylabel('Temperature (deg C)');
title('Integrated Plant: Four-Core Temperature');

legend('Core 1','Core 2','Core 3','Core 4', ...
       'Thermal limit','Location','best');
grid on;

%% Plot 2: Power consumption
figure;

plot(time,power_total,'LineWidth',1.5);

xlabel('Time (seconds)');
ylabel('Power (W)');
title('Integrated Plant: Core Power Consumption');

legend('Core 1','Core 2','Core 3','Core 4', ...
       'Location','best');
grid on;

%% Plot 3: Frequency selection
figure;

stairs(time,frequency,'LineWidth',1.5);

xlabel('Time (seconds)');
ylabel('Frequency (GHz)');
title('Integrated Plant: DVFS Frequency');

legend('Core 1','Core 2','Core 3','Core 4', ...
       'Location','best');
grid on;

%% Display results
disp('Maximum temperatures (deg C):');
disp(max_temperature);

disp('Average temperatures (deg C):');
disp(average_temperature);

disp('Average power (W):');
disp(average_power);

disp('Approximate energy per core (J):');
disp(total_energy);

fprintf('Integrated plant simulation completed.\n');

%% Save all integrated simulation results
save('integrated_plant_data.mat', ...
    'time','workload','frequency','voltage', ...
    'power_dynamic','power_total','T', ...
    'max_temperature','average_temperature', ...
    'average_power','total_energy');

fprintf('Results saved to integrated_plant_data.mat\n');