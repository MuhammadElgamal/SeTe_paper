function [V, J, Vmp, Jmp, Pmp, Voc, Jsc, FF] = run_simulation(definition_loc)
codes_dir = "G:\My Drive\Muhammad's Stuff\Work\Research\Independent Research\2025\Solar Cell Research with Dr. Shaker\Code Customized for SeTe paper";
script_loc = codes_dir + "\creation_script.script";
results_loc = codes_dir + "\results.txt";
generated_loc = codes_dir+ "\generated_code.script";
scaps_loc = "C:\Program Files (x86)\Scaps3311";
%% Reading script files and modifying them
script = fileread(script_loc);
script = replace(script, ["definition_loc", "results_loc"], [definition_loc, results_loc]);
file = fopen(generated_loc, "w");
fwrite(file, script);
fclose(file);
%% Writing the CMD command
command = """" + scaps_loc + "\scaps3311.exe" + """" ;
command = command + " " + """" + generated_loc + """";
system(command);
%% Analyzing Results
% you need to reprocess the reading operation
[V, J] = read_VJ(results_loc);
Jsc = J(1);
Voc = V(end);
Pmp = max(V.*J);
Vmp = V (V.*J == Pmp);
Jmp = J (V == Vmp);
FF = (Pmp / (Voc * Jsc));
end