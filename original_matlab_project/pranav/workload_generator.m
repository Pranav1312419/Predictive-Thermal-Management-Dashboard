%% Step 2: Four-Core Workload Generator

clear;
clc;
close all;

%% Load simulation parameters
run('parameters.m');

%% Create workload matrix
% Each row represents one time instant.
% Each column represents one processor core.
% Workload is expressed as a fraction from 0 to 1.

workload = zeros(length(time), N);

for k = 1:length(time)

    t = time(k);

    if t < 20
        workload(k,:) = [0.20 0.30 0.15 0.25];

    elseif t < 40
        workload(k,:) = [0.50 0.40 0.60 0.45];

    elseif t < 60
        workload(k,:) = [0.90 0.70 0.95 0.80];

    elseif t < 80
        workload(k,:) = [0.40 0.80 0.50 0.30];

    else
        workload(k,:) = [0.85 0.90 0.75 0.95];
    end

end

%% Plot workload of all four cores
figure;

plot(time, workload(:,1)*100, 'LineWidth', 1.5);
hold on;
plot(time, workload(:,2)*100, 'LineWidth', 1.5);
plot(time, workload(:,3)*100, 'LineWidth', 1.5);
plot(time, workload(:,4)*100, 'LineWidth', 1.5);

xlabel('Time (seconds)');
ylabel('Workload (%)');
title('Four-Core Processor Workload');
legend('Core 1', 'Core 2', 'Core 3', 'Core 4', ...
    'Location', 'best');

grid on;
ylim([0 100]);

%% Save generated workload
save('workload_data.mat', 'time', 'workload');

fprintf('Workload generation completed successfully.\n');
fprintf('Number of samples: %d\n', length(time));
fprintf('Number of cores: %d\n', N);
fprintf('Saved as workload_data.mat\n');