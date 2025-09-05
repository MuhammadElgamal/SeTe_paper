function [V, J] = read_VJ(filename)
    % Reads SCAPS results file and extracts V and J columns
    %
    % Input:
    %   filename - path to results.txt
    %
    % Output:
    %   V - voltage values (V)
    %   J - current density values (mA/cm^2)

    % Open file
    fid = fopen(filename, 'r');
    if fid == -1
        error('Could not open file: %s', filename);
    end

    % Skip lines until reaching the table header "index V (V) J (mA/cm²)..."
    line = '';
    while ischar(line)
        line = fgetl(fid);
        if contains(line, 'index') && contains(line, 'V (V)')
            break;
        end
    end

    % Read the numeric data after the header line
    data = textscan(fid, '%f %f %f %f %f %f %f');
    fclose(fid);

    % Extract V and J (2nd and 3rd columns)
    V = data{2};
    J = data{3};
end
