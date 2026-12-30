%% Predictive Thermal Management
% Step 1: Define simulation parameters

clear;
clc;
close all;

%% Simulation settings
N = 4;                  % Number of processor cores
Ts = 0.1;                % Sampling time in seconds
simulation_time = 100;   % Total simulation time in seconds

time = (0:Ts:simulation_time)';

%% Ambient and thermal settings
T_ambient = 25;          % Ambient temperature in degree Celsius
T_max = 85;               % Assumed maximum temperature in degree Celsius

%% Initial core temperatures
T_initial = [40; 40; 40; 40];

%% DVFS operating points
frequency_levels = [0.8 1.0 1.2 1.5 1.8 2.0];
% Frequency in GHz

voltage_levels = [0.75 0.80 0.85 0.90 0.95 1.00];
% Voltage in volts

%% Display configuration
fprintf('Project parameters loaded successfully.\n');
fprintf('Number of cores: %d\n', N);
fprintf('Simulation duration: %.1f seconds\n', simulation_time);
fprintf('Sampling time: %.2f seconds\n', Ts);
fprintf('Ambient temperature: %.1f deg C\n', T_ambient);
fprintf('Assumed temperature limit: %.1f deg C\n', T_max);

disp('Frequency levels (GHz):');
disp(frequency_levels);

disp('Voltage levels (V):');
disp(voltage_levels);