%% Improved Four-Core Predictive Thermal Management Controller
% Workload-aware MPC with thermal constraints and switching penalty.
% Uses coordinate search; it is not a globally optimal MPC solver.

clear;
clc;
close all;

%% 1. Load simulation parameters and workload
run('parameters.m');

data = load('workload_data.mat');
time = data.time(:);
workload = data.workload;

num_samples = length(time);

assert(size(workload,1) == num_samples && size(workload,2) == N, ...
    'Workload dimensions do not match the simulation parameters.');

%% 2. Thermal model parameters
Cth = 0.5 * ones(N,1);       % J/K
Gambient = 0.08 * ones(N,1); % W/K
Gcoupling = 0.015;             % W/K

%% 3. Power model parameters
Ceff = 0.8 * ones(1,N);
P_leak = 0.15 * ones(1,N);

%% 4. MPC settings
prediction_horizon = 10;       % 10 samples = 1 second
control_interval_steps = 10;   % Re-optimize every 1 second

T_soft = 78;                   % Soft temperature target (deg C)
T_safe = T_max;                % Predicted hard temperature limit

% Objective weights: initial tuning values, not calibrated constants
wT = 10;                       % Temperature penalty
wP = 1.0;                      % Power penalty
wPerf = 1.5;                   % Workload-weighted performance penalty
wSwitch = 0.05;                % Frequency-level switching penalty

num_levels = length(frequency_levels);

%% 5. Initialize simulation
T = zeros(num_samples,N);
T(1,:) = T_initial(:)';

frequency_level = 3 * ones(1,N);

frequency = zeros(num_samples,N);
voltage = zeros(num_samples,N);
power_total = zeros(num_samples,N);

% Diagnostic data
predicted_peak_temperature = nan(num_samples,N);
no_feasible_candidate = false(num_samples,1);

%% 6. Closed-loop MPC simulation
for k = 1:num_samples

    %% Re-optimize the operating points periodically
    if k == 1 || mod(k-1,control_interval_steps) == 0

        idx_end = min(num_samples, ...
            k + prediction_horizon - 1);

        future_workload = mean(workload(k:idx_end,:),1);

        % Coordinate search: optimize each core sequentially
        for i = 1:N

            previous_level = frequency_level(i);
            best_level = 1;   % Conservative fallback
            best_cost = inf;
            found_feasible = false;

            for candidate_level = 1:num_levels

                candidate_levels = frequency_level;
                candidate_levels(i) = candidate_level;

                candidate_frequency = ...
                    frequency_levels(candidate_levels);

                candidate_voltage = ...
                    voltage_levels(candidate_levels);

                predicted_T = T(k,:)';
                total_cost = 0;
                feasible = true;

                %% Predict temperature over the horizon
                for h = 1:prediction_horizon

                    P_dynamic = future_workload .* ...
                        (Ceff .* candidate_voltage.^2 .* ...
                        candidate_frequency);

                    P = P_dynamic(:) + P_leak(:);

                    heat_loss = Gambient .* ...
                        (predicted_T - T_ambient);

                    heat_coupling = zeros(N,1);

                    for a = 1:N
                        for b = 1:N
                            if abs(a-b) == 1
                                heat_coupling(a) = ...
                                    heat_coupling(a) + ...
                                    Gcoupling * ...
                                    (predicted_T(b)-predicted_T(a));
                            end
                        end
                    end

                    dTdt = (P - heat_loss + heat_coupling) ./ Cth;

                    predicted_T = predicted_T + Ts*dTdt;

                    % Reject candidates predicted to exceed the limit
                    if any(predicted_T > T_safe)
                        feasible = false;
                        break;
                    end

                    %% Cost function
                    temperature_cost = ...
                        wT * sum(max(predicted_T-T_soft,0).^2);

                    power_cost = wP * sum(P);

                    % Penalize lost performance, weighted by workload.
                    % Higher workload makes higher frequency more valuable.
                    performance_loss = sum(future_workload .* ...
                        (1 - candidate_frequency ./ max(frequency_levels)));

                    performance_cost = wPerf * performance_loss;

                    % Penalize changes from the currently applied levels.
                    switching_cost = wSwitch * ...
                        sum(abs(candidate_levels-frequency_level));

                    total_cost = total_cost + ...
                        temperature_cost + power_cost + ...
                        performance_cost + switching_cost;
                end

                %% Keep the lowest-cost feasible candidate
                if feasible && total_cost < best_cost
                    best_cost = total_cost;
                    best_level = candidate_level;
                    found_feasible = true;
                end

            end

            %% Apply selected level or conservative fallback
            if found_feasible
                frequency_level(i) = best_level;
            else
                frequency_level(i) = 1;
                no_feasible_candidate(k) = true;
            end

        end
    end

    %% 7. Apply selected frequency and voltage
    frequency(k,:) = frequency_levels(frequency_level);
    voltage(k,:) = voltage_levels(frequency_level);

    %% 8. Calculate actual power
    P_dynamic = workload(k,:) .* ...
        (Ceff .* voltage(k,:).^2 .* frequency(k,:));

    power_total(k,:) = P_dynamic + P_leak;

    %% 9. Update actual thermal plant
    if k < num_samples

        current_T = T(k,:)';
        current_P = power_total(k,:)';

        heat_loss = Gambient .* ...
            (current_T - T_ambient);

        heat_coupling = zeros(N,1);

        for a = 1:N
            for b = 1:N
                if abs(a-b) == 1
                    heat_coupling(a) = heat_coupling(a) + ...
                        Gcoupling * ...
                        (current_T(b)-current_T(a));
                end
            end
        end

        dTdt = (current_P - heat_loss + heat_coupling) ./ Cth;

        T(k+1,:) = (current_T + Ts*dTdt)';

    end

end

%% 10. Calculate performance metrics
max_temperature = max(T,[],1);
average_temperature = mean(T,1);
average_power = mean(power_total,1);
total_energy = sum(power_total,1)*Ts;

total_power = sum(power_total,2);
average_total_power = mean(total_power);
total_energy_all_cores = sum(total_energy);

temperature_violations = sum(T(:) > T_safe);

throughput_proxy = trapz(time, ...
    sum(workload .* frequency,2));

%% 11. Plot temperatures
figure;

plot(time,T,'LineWidth',1.5);
hold on;
yline(T_safe,'r--','Thermal limit','LineWidth',1.5);
yline(T_soft,'k:','Soft target','LineWidth',1.2);

xlabel('Time (seconds)');
ylabel('Temperature (deg C)');
title('Improved MPC: Four-Core Temperatures');

legend('Core 1','Core 2','Core 3','Core 4', ...
    'Thermal limit','Soft target','Location','best');
grid on;

%% 12. Plot frequencies
figure;

stairs(time,frequency,'LineWidth',1.5);

xlabel('Time (seconds)');
ylabel('Frequency (GHz)');
title('Improved MPC: Frequency Selection');

legend('Core 1','Core 2','Core 3','Core 4', ...
    'Location','best');
grid on;

%% 13. Plot total power
figure;

plot(time,total_power,'LineWidth',1.5);

xlabel('Time (seconds)');
ylabel('Total power (W)');
title('Improved MPC: Total Processor Power');
grid on;

%% 14. Display results
fprintf('\n===== IMPROVED MPC RESULTS =====\n');

fprintf('Maximum temperature: %.2f deg C\n', max(T(:)));
fprintf('Mean temperature: %.2f deg C\n', mean(T(:)));
fprintf('Minimum thermal margin: %.2f deg C\n', ...
    T_safe-max(T(:)));

fprintf('Temperature samples above limit: %d\n', ...
    temperature_violations);

fprintf('Average total power: %.3f W\n', average_total_power);
fprintf('Total energy across all cores: %.3f J\n', ...
    total_energy_all_cores);

fprintf('Throughput proxy: %.3f GHz-workload units\n', ...
    throughput_proxy);

fprintf('Control updates with no feasible candidate: %d\n', ...
    sum(no_feasible_candidate));

fprintf('\nMaximum temperature per core (deg C):\n');
disp(max_temperature);

fprintf('Average power per core (W):\n');
disp(average_power);

%% 15. Frequency-level utilization
frequency_usage = zeros(1,num_levels);

for lev = 1:num_levels
    frequency_usage(lev) = ...
        100*mean(abs(frequency(:)-frequency_levels(lev)) < 1e-8);
end

fprintf('Frequency-level utilization (percent):\n');
disp(array2table(frequency_usage, ...
    'VariableNames', compose('GHz_%g',frequency_levels)));

%% 16. Save results
save('mpc_results.mat', ...
    'time','workload','T','frequency','voltage','power_total', ...
    'max_temperature','average_temperature','average_power', ...
    'total_energy','average_total_power','total_energy_all_cores', ...
    'throughput_proxy','no_feasible_candidate','frequency_usage');

fprintf('\nImproved MPC simulation completed.\n');
fprintf('Results saved as mpc_results.mat\n');