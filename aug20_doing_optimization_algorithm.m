clc; clear all; close all;
% Edit your objective and bounds here:
% lb = [0.4, 0.03, 12, 15, 5.1];
% ub = [2, 0.1, 16, 19, 5.8];

% Actual boundaries 
lb = [0.4, 0.03, 13, 15, 5.1];
ub = [2, 0.1, 16, 18, 5.5];

% best is x = [1.992356 0.041450 12.020116 18.935668 5.779533 ], y = 22.590286
% let x = [1.992, 0.041 1e12 8.6e18 5.78] 
% 150 50 was the most comprehensie evaluation
% GA (maximize by minimizing -f)
fitness = @(x) -f(x);
optsGA = optimoptions('ga', ...
    'UseParallel', false, ...         % non-parallel as requested
    'PopulationSize', 25, ...
    'MaxGenerations', 50, ...
    'FunctionTolerance', 1e-1, ...
    'EliteCount', 3, ...
    'CrossoverFraction', 0.8, ...
    'MutationFcn', @mutationadaptfeasible, ...
    'Display', 'iter', ...
    'OutputFcn', @gaProgressVsTimeFull);

nvars = 5;
[x_ga, fval_ga] = ga(fitness, nvars, [],[],[],[], lb, ub, [], optsGA);
x_best = x_ga;
y_best = -fval_ga;

% Retrieve logged progress (minutes, seconds, etc.)
progress = getappdata(0, 'ga_time_progress_full');

fprintf('\nGA best: y = %.6g at x = [%g %g %g %g %g]\n', y_best, x_best);

%% --------- OPTIONAL local polish (still non-parallel) ----------

% x_best = [1.992 0.041 12.01 log10(8.6e18) 5.78];
optsLC = optimoptions('fmincon','Algorithm','interior-point','Display','iter');
[x_opt, fval_opt] = fmincon(@(x)-f(x), x_best, [],[],[],[], lb, ub, [], optsLC);
x_best = x_opt; y_best = -fval_opt;
fprintf('Post-polish: y = %.6g at x = [%g %g %g]\n', y_best, x_best);
progress = getappdata(0, 'ga_time_progress_full'); % same logging figure remains
%}

%% ================= Output Function (minutes on x-axes) =================
function [state, options, optchanged] = gaProgressVsTimeFull(options, state, flag)
    % Live GA dashboard (time axis in MINUTES):
    %  - Best-so-far y, mean y (gen), std y (gen) vs time (min)
    %  - Best-so-far x1,x2,x3 vs time (min)
    %  - Total function evaluations vs time (min)
    %  - Stall generations vs time (min)
    persistent t0
    optchanged = false;

    progTag = 'ga_time_progress_full';
    axTag   = 'ga_time_plot_axes_full';

    switch flag
        case 'init'
            if isappdata(0, progTag), rmappdata(0, progTag); end
            if isappdata(0, axTag),   rmappdata(0, axTag);   end
            S = struct('tSec',[], 'tMin',[], ...
                       'y',[], 'yavg',[], 'ystd',[], ...
                       'x',[], 'fev',[], 'stall',[]);
            setappdata(0, progTag, S);
            t0 = tic;

            fh = figure(99); clf(fh); set(fh,'Name','GA Progress vs Time');
            tl = tiledlayout(fh,2,2,'TileSpacing','compact','Padding','compact');

            ax1 = nexttile(tl); title(ax1,'Best / Mean / Std(y) vs time');
            xlabel(ax1,'Elapsed time (min)'); ylabel(ax1,'y'); grid(ax1,'on');

            ax2 = nexttile(tl); title(ax2,'Best x vs time');
            xlabel(ax2,'Elapsed time (min)'); ylabel(ax2,'x-components');
            grid(ax2,'on'); hold(ax2,'on');

            ax3 = nexttile(tl); title(ax3,'Function evaluations vs time');
            xlabel(ax3,'Elapsed time (min)'); ylabel(ax3,'Total f-evals'); grid(ax3,'on');

            ax4 = nexttile(tl); title(ax4,'Stall generations vs time');
            xlabel(ax4,'Elapsed time (min)'); ylabel(ax4,'Stall gen'); grid(ax4,'on');

            setappdata(0, axTag, struct('ax1',ax1,'ax2',ax2,'ax3',ax3,'ax4',ax4));
            drawnow;

        case 'iter'
            P  = getappdata(0, progTag);
            AX = getappdata(0, axTag);

            % elapsed time
            tSec = toc(t0);
            tMin = tSec/60;

            % convert GA scores (-f) back to y = f
            ypop = -state.Score;
            [y_best_gen, idx] = max(ypop);
            x_best_gen = state.Population(idx,:);
            y_mean_gen = mean(ypop);
            y_std_gen  = std(ypop);

            % best-so-far logic
            tol = max(1e-12, options.FunctionTolerance);
            if isempty(P.y)
                y_best = y_best_gen; x_best = x_best_gen;
            else
                if y_best_gen > P.y(end) + tol
                    y_best = y_best_gen; x_best = x_best_gen;
                else
                    y_best = P.y(end);
                    x_best = P.x(end,:);
                end
            end

            % stall generations (prefer GA bookkeeping if present)
            if isfield(state,'LastImprovement')
                stallGen = max(0, state.Generation - state.LastImprovement);
            else
                if isempty(P.stall), stallGen = 0;
                else, stallGen = P.stall(end) + double(y_best <= P.y(end));
                end
            end

            % cumulative function evaluations
            if isfield(state,'FunEval')
                fev = state.FunEval;
            else
                fev = (isempty(P.fev))*0 + (~isempty(P.fev))*P.fev(end) + numel(ypop);
            end

            % append logs
            P.tSec(end+1)    = tSec;
            P.tMin(end+1)    = tMin;
            P.y(end+1)       = y_best;
            P.yavg(end+1)    = y_mean_gen;
            P.ystd(end+1)    = y_std_gen;
            P.x(end+1,1:5)   = x_best;
            P.fev(end+1)     = fev;
            P.stall(end+1)   = stallGen;
            setappdata(0, progTag, P);

            % live plots (minutes on x-axis)
            % (1) y curves
            plot(AX.ax1, P.tMin, P.y, 'LineWidth',1.6); hold(AX.ax1,'on');
            plot(AX.ax1, P.tMin, P.yavg, '--', 'LineWidth',1.2);
            plot(AX.ax1, P.tMin, P.ystd,  ':', 'LineWidth',1.2);
            legend(AX.ax1, {'Best-so-far y','Mean y (gen)','Std y (gen)'}, 'Location','best');
            hold(AX.ax1,'off');

            % (2) x components (best-so-far)
            cla(AX.ax2); hold(AX.ax2,'on');
            plot(AX.ax2, P.tMin, P.x(:,1), 'LineWidth',1.2);
            plot(AX.ax2, P.tMin, P.x(:,2), 'LineWidth',1.2);
            plot(AX.ax2, P.tMin, P.x(:,3), 'LineWidth',1.2);
            plot(AX.ax2, P.tMin, P.x(:,4), 'LineWidth',1.2);
            plot(AX.ax2, P.tMin, P.x(:,5), 'LineWidth',1.2);

            legend(AX.ax2, {'x_1','x_2','x_3', 'x_4', 'x_5'}, 'Location','best');
            hold(AX.ax2,'off');

            % (3) total function evaluations (step)
            stairs(AX.ax3, P.tMin, P.fev, 'LineWidth',1.2);

            % (4) stall generations (step)
            stairs(AX.ax4, P.tMin, P.stall, 'LineWidth',1.2);

            drawnow limitrate;

        case 'done'
            % nothing extra; figure persists
    end
end
