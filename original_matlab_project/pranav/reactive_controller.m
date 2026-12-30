%% Step 7: Reactive Thermal Controller
% Temperature-based DVFS control for four processor cores.
% This is a baseline controller, not predictive MPC.

clear;
clc;
close all;

%% Load simulation parameters
run('parameters.m');

%% Load workload
data = load('workload_data.mat');

time = data.time;
workload = data.workload;

num_samples = length(time);

%% Thermal parameters
Cth = 0.5 * ones(N,1);          % J/K
Gambient = 0.08 * ones(N,1);    % W/K
Gcoupling = 0.015;               % W/K

%% Power parameters
Ceff = 0.8 * ones(1,N);         % nF
P_leak = 0.15 * ones(1,N);      % W

%% Controller thresholds
T_high = 80;    % Reduce frequency above this temperature
T_low = 70;     % Increase frequency below this temperature

control_interval = 1.0;  % Control decision every 1 second

%% Initialize system
T = zeros(num_samples,N);
T(1,:) = T_initial';

frequency_level = 3 * ones(1,N);

frequency = zeros(num_samples,N);
voltage = zeros(num_samples,N);
power_total = zeros(num_samples,N);

%% Closed-loop simulation
for k = 1:num_samples

    % Make a new control decision every 1 second
    if mod(round(time(k)/Ts), round(control_interval/Ts)) == 0

        for i = 1:N

            if T(k,i) > T_high
                frequency_level(i) = max(1,frequency_level(i)-1);

            elseif T(k,i) < T_low
                frequency_level(i) = min(6,frequency_level(i)+1);

            end

        end

    end

    % Apply selected operating points
    for i = 1:N
        frequency(k,i) = frequency_levels(frequency_level(i));
        voltage(k,i) = voltage_levels(frequency_level(i));
    end

    % Calculate power using current workload and DVFS
    power_dynamic = workload(k,:) .* ...
        Ceff .* voltage(k,:).^2 .* frequency(k,:);

    power_total(k,:) = power_dynamic + P_leak;

    % Update temperatures unless at the final time sample
    if k < num_samples

        current_T = T(k,:)';
        current_P = power_total(k,:)';

        heat_loss = Gambient .* (current_T-T_ambient);

        heat_coupling = zeros(N,1);

        for i = 1:N
            for j = 1:N
                if abs(i-j) == 1
                    heat_coupling(i) = heat_coupling(i) + ...
                        Gcoupling*(current_T(j)-current_T(i));
                end
            end
        end

        dTdt = (current_P-heat_loss+heat_coupling)./Cth;

        T(k+1,:) = (current_T+Ts*dTdt)';

    end

end

%% Calculate results
max_temperature = max(T,[],1);
average_temperature = mean(T,1);
average_power = mean(power_total,1);

%% Plot temperature
figure;

plot(time,T,'LineWidth',1.5);
hold on;
yline(T_max,'r--','Thermal limit','LineWidth',1.5);

xlabel('Time (seconds)');
ylabel('Temperature (deg C)');
title('Reactive Thermal Controller: Core Temperatures');

legend('Core 1','Core 2','Core 3','Core 4', ...
       'Thermal limit','Location','best');
grid on;

%% Plot frequency
figure;

stairs(time,frequency,'LineWidth',1.5);

xlabel('Time (seconds)');
ylabel('Frequency (GHz)');
title('Reactive Thermal Controller: DVFS Response');

legend('Core 1','Core 2','Core 3','Core 4', ...
       'Location','best');
grid on;

%% Plot power
figure;

plot(time,power_total,'LineWidth',1.5);

xlabel('Time (seconds)');
ylabel('Power (W)');
title('Reactive Thermal Controller: Power Consumption');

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

%% Save results
save('reactive_results.mat', ...
    'time','workload','T','frequency','voltage', ...
    'power_total','max_temperature','average_temperature', ...
    'average_power');

fprintf('Reactive controller simulation completed.\n');
fprintf('Results saved as reactive_results.mat\n');