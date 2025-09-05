function y = f(x)
d1 = x(1); d2 = x(2); Nt = x(3); ND = x(4);  WF = x(5);

try
    [~, ~, ~, ~, y, ~, ~, ~, ~] = change_cell_parameters(d1,d2,Nt,ND, WF);
catch
    y = 0;
end
fprintf('x = [%f %f %f %f %f ], y = %f\n', x(1), x(2), x(3), x(4), x(5), y);
end