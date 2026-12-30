%% Four-Core Thermal Stress Test - Corrected
clear; clc; close all;

run('parameters.m');

%% Thermal parameters: all column vectors
Cth = 0.5 * ones(N,1);
Gambient = 0.08 * ones(N,1);
Gcoupling = 0.015;

Ceff = 0.8 * ones(N,1);
P_leak = 0.15 * ones(N,1);

%% Constant maximum workload
num_samples = length(time);
stress_workload = ones(num_samples,N);

stress_frequency = max(frequency_levels);
stress_voltage = max(voltage_levels);

% Explicit column vector: one power value per core
P_core = stress_workload(1,:)' .* ...
    (Ceff * stress_voltage^2 * stress_frequency) + P_leak;

%% Initialize temperatures
T_stress = zeros(num_samples,N);
T_stress(1,:) = T_initial(:)';

%% Simulate thermal response
for k = 1:num_samples-1

    current_T = T_stress(k,:)';

    % Ensure all vectors have dimensions N-by-1
    current_P = P_core(:);
    heat_loss = Gambient .* (current_T - T_ambient);
    heat_coupling = zeros(N,1);

    for a = 1:N
        for b = 1:N
            if abs(a-b) == 1
                heat_coupling(a) = heat_coupling(a) + ...
                    Gcoupling * (current_T(b)-current_T(a));
            end
        end
    end

    % Every term is N-by-1
    dTdt = (current_P - heat_loss + heat_coupling) ./ Cth;

    next_T = current_T + Ts*dTdt;
    T_stress(k+1,:) = next_T(:)';
end

%% Report results
fprintf('\n===== THERMAL STRESS TEST =====\n');
fprintf('Workload on each core: 100%%\n');
fprintf('Frequency: %.2f GHz\n', stress_frequency);
fprintf('Voltage: %.2f V\n', stress_voltage);
fprintf('Power per core: %.3f W\n', P_core(1));
fprintf('Maximum temperature: %.2f deg C\n', max(T_stress(:)));
fprintf('Final temperatures (deg C):\n');
disp(T_stress(end,:));

if any(T_stress(:) > T_max)
    fprintf('Thermal limit exceeded under stress.\n');
else
    fprintf('Thermal limit not exceeded under stress.\n');
end

%% Plot results
figure;
plot(time,T_stress,'LineWidth',1.5);
hold on;
yline(T_max,'r--','Thermal limit');

xlabel('Time (seconds)');
ylabel('Temperature (deg C)');
title('Four-Core Thermal Stress Test');
legend('Core 1','Core 2','Core 3','Core 4', ...
    'Thermal limit','Location','best');
grid on;