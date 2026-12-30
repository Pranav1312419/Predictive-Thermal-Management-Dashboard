%% Step 8: Four-Core Temperature Predictor
% Predicts future temperatures using the thermal model.
% Assumes workload and operating points remain constant
% during the prediction horizon.

clear;
clc;
close all;

%% Load simulation parameters
run('parameters.m');

%% Load integrated simulation results
data = load('integrated_plant_data.mat');

time = data.time;
T_actual = data.T;
power_total = data.power_total;

workload = data.workload;
frequency = data.frequency;
voltage = data.voltage;

%% Thermal model parameters
Cth = 0.5 * ones(N,1);           % J/K
Gambient = 0.08 * ones(N,1);     % W/K
Gcoupling = 0.015;                % W/K

%% Prediction settings
prediction_horizon = 5;           % Seconds
prediction_steps = round(prediction_horizon/Ts);

% Select a prediction starting time within a stable
% workload interval (20 to 40 seconds).
start_time = 30;

[~,start_index] = min(abs(time-start_time));

%% Get current processor state
T_start = T_actual(start_index,:)';

% Assume workload and operating points stay constant
% at their values at the prediction starting time.
P_future = power_total(start_index,:)';

%% Initialize prediction arrays
prediction_time = (0:prediction_steps)' * Ts;

T_predicted = zeros(prediction_steps+1,N);
T_predicted(1,:) = T_start';

%% Predict future temperatures
for k = 1:prediction_steps

    current_T = T_predicted(k,:)';

    % Heat dissipated to ambient
    heat_loss = Gambient .* (current_T-T_ambient);

    % Heat exchanged between adjacent cores
    heat_coupling = zeros(N,1);

    for i = 1:N
        for j = 1:N

            if abs(i-j) == 1
                heat_coupling(i) = heat_coupling(i) + ...
                    Gcoupling*(current_T(j)-current_T(i));
            end

        end
    end

    % Thermal state equation
    dTdt = (P_future-heat_loss+heat_coupling)./Cth;

    % Forward Euler prediction
    T_predicted(k+1,:) = (current_T+Ts*dTdt)';

end

%% Plot predicted temperatures
figure;

plot(prediction_time,T_predicted(:,1),'LineWidth',1.5);
hold on;
plot(prediction_time,T_predicted(:,2),'LineWidth',1.5);
plot(prediction_time,T_predicted(:,3),'LineWidth',1.5);
plot(prediction_time,T_predicted(:,4),'LineWidth',1.5);

yline(T_max,'r--','Thermal limit','LineWidth',1.5);

xlabel('Prediction Horizon (seconds)');
ylabel('Temperature (deg C)');
title('Predicted Temperatures of Four Processor Cores');

legend('Core 1','Core 2','Core 3','Core 4', ...
       'Thermal limit','Location','best');

grid on;

%% Display predicted temperatures at the horizon end
disp('Initial temperatures (deg C):');
disp(T_start');

disp('Predicted temperatures after 5 seconds (deg C):');
disp(T_predicted(end,:));

%% Save prediction data
save('prediction_data.mat', ...
    'prediction_time','T_start','T_predicted', ...
    'P_future','start_time','prediction_horizon');

fprintf('Temperature prediction completed successfully.\n');
fprintf('Saved results as prediction_data.mat\n');