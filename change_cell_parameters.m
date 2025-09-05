function [V, J, Vmp, Jmp, Pmp, Voc, Jsc, FF, time] = change_cell_parameters(d1,d2,Nt,ND, WF)
 % originally 1, 0.06 and 5.1

%% Reading layers
tic;
definition_loc ="G:\My Drive\Muhammad's Stuff\Work\Research\Independent Research\2025\Solar Cell Research with Dr. Shaker\Code Customized for SeTe paper\initial_HTLfree_SeTe.def";
[layers, srh, ~, back, ~] = parse_scaps_blocks(definition_loc, false);
%% Modifying the first layer and writing a new def file
%------------- Input parameters --------------------

A = layers{1};
B = A;
B.Params.d = d1 * 1e-6;
B = refresh_scaps_rawlines(B);
replace_scaps_block_rawlines_to(definition_loc,"modified_def_file.def", A, B);

A = layers{2};
B = A;
B.Params.d = d2 * 1e-6;
B.Params.Nd_uniform_ = 10^ND * 1e6 /B.Params.Nd_uniform_(1).* B.Params.Nd_uniform_ ;
B = refresh_scaps_rawlines(B);
replace_scaps_block_rawlines_to("modified_def_file.def","modified_def_file.def", A, B);

A = back{1};
B = A;
B.Params.Fi_m = WF;
B = refresh_scaps_rawlines(B);
replace_scaps_block_rawlines_to("modified_def_file.def","modified_def_file.def", A, B);
%--------------- Parameters Kept constant ---------------
A = srh{1};
B = A;
B.Params.Nt_uniform_ = 10^Nt *1e6 /B.Params.Nt_uniform_(1) * B.Params.Nt_uniform_;
B = refresh_scaps_rawlines(B);
replace_scaps_block_rawlines_to("modified_def_file.def","modified_def_file.def", A, B);


%% Studying the effect of changing the epsilon of the parameters
[V, J, Vmp, Jmp, Pmp, Voc, Jsc, FF] = run_simulation("G:\My Drive\Muhammad's Stuff\Work\Research\Independent Research\2025\Solar Cell Research with Dr. Shaker\Code Customized for SeTe paper\modified_def_file.def");
time = toc;

end