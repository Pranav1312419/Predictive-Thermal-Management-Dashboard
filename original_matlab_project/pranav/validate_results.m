clear; clc; close all;

%% Load simulation results
baseline = load('integrated_plant_data.mat');
reactive = load('reactive_results.mat');
mpc = load('mpc_results.mat');

fprintf('\n========================================\n');
fprintf(' FOUR-CORE MODEL VALIDATION REPORT\n');
fprintf('========================================\n');

%% Check required variables
required = {'time','T','workload','frequency','voltage','power_total'};

files = {baseline, reactive, mpc};
names = {'Open-loop DVFS','Reactive controller','Predictive MPC'};

for n = 1:length(files)
    fprintf('\nChecking %s...\n', names{n});

    for j = 1:length(required)
        if ~isfield(files{n}, required{j})
            error('%s is missing variable: %s', ...
                names{n}, required{j});
        end
    end

    fprintf('  Required variables: PASS\n');
end

%% Validate time vectors
time = baseline.time(:);

assert(length(time) > 1, 'Time vector is too short.');
assert(all(isfinite(time)), 'Time contains invalid values.');
assert(all(diff(time) > 0), 'Time must increase strictly.');

assert(isequal(time, reactive.time(:)), ...
    'Reactive controller time does not match baseline.');

assert(isequal(time, mpc.time(:)), ...
    'MPC time does not match baseline.');

fprintf('\nTime-vector consistency: PASS\n');

%% Validate array dimensions and numerical values
for n = 1:length(files)

    D = files{n};

    assert(size(D.T,1) == length(time) && size(D.T,2) == 4, ...
        '%s temperature array must be time-by-four-cores.', names{n});

    assert(isequal(size(D.workload), size(D.T)), ...
        '%s workload dimensions are incorrect.', names{n});

    assert(isequal(size(D.frequency), size(D.T)), ...
        '%s frequency dimensions are incorrect.', names{n});

    assert(isequal(size(D.voltage), size(D.T)), ...
        '%s voltage dimensions are incorrect.', names{n});

    assert(isequal(size(D.power_total), size(D.T)), ...
        '%s power dimensions are incorrect.', names{n});

    assert(all(isfinite(D.T(:))), ...
        '%s has invalid temperature values.', names{n});

    assert(all(isfinite(D.workload(:))), ...
        '%s has invalid workload values.', names{n});

    assert(all(isfinite(D.frequency(:))), ...
        '%s has invalid frequency values.', names{n});

    assert(all(isfinite(D.voltage(:))), ...
        '%s has invalid voltage values.', names{n});

    assert(all(isfinite(D.power_total(:))), ...
        '%s has invalid power values.', names{n});

    assert(all(D.workload(:) >= 0 & D.workload(:) <= 1), ...
        '%s workload must be between 0 and 1.', names{n});

    assert(all(D.frequency(:) > 0), ...
        '%s contains non-positive frequencies.', names{n});

    assert(all(D.voltage(:) > 0), ...
        '%s contains non-positive voltages.', names{n});

    assert(all(D.power_total(:) >= 0), ...
        '%s contains negative power.', names{n});

    fprintf('%s numerical checks: PASS\n', names{n});
end

%% Check allowed DVFS operating points
allowed_frequency = [0.8 1.0 1.2 1.5 1.8 2.0];
allowed_voltage = [0.75 0.80 0.85 0.90 0.95 1.00];

for n = 1:length(files)

    D = files{n};

    for j = 1:length(allowed_frequency)
        % Each frequency and voltage must belong to the allowed set.
    end

    freq_error = min(abs(D.frequency(:) - allowed_frequency), [], 2);
    volt_error = min(abs(D.voltage(:) - allowed_voltage), [], 2);

    assert(all(freq_error < 1e-8), ...
        '%s uses an unapproved frequency level.', names{n});

    assert(all(volt_error < 1e-8), ...
        '%s uses an unapproved voltage level.', names{n});

    fprintf('%s DVFS-level checks: PASS\n', names{n});
end

%% Check that all four cores are represented
fprintf('\nSimulation duration: %.2f seconds\n', time(end)-time(1));
fprintf('Time steps: %d\n', length(time));
fprintf('Number of cores: 4\n');

%% Summary of results
fprintf('\n===== TEMPERATURE AND POWER SUMMARY =====\n');

for n = 1:length(files)

    D = files{n};

    fprintf('\n%s\n', names{n});
    fprintf('  Maximum core temperature: %.2f deg C\n', max(D.T(:)));
    fprintf('  Mean core temperature:    %.2f deg C\n', mean(D.T(:)));
    fprintf('  Maximum total power:      %.3f W\n', max(sum(D.power_total,2)));
    fprintf('  Mean total power:         %.3f W\n', mean(sum(D.power_total,2)));
    fprintf('  Samples above 85 deg C:   %d\n', sum(D.T(:) > 85));
end

fprintf('\n========================================\n');
fprintf('ALL VALIDATION CHECKS PASSED\n');
fprintf('This confirms data consistency, not yet physical accuracy.\n');
fprintf('========================================\n');