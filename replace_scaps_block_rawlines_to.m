function nRepl = replace_scaps_block_rawlines_to(defFileIn, defFileOut, A, B, opts)
%REPLACE_SCAPS_BLOCK_RAWLINES_TO
% Find A.RawLines in defFileIn and replace them with B.RawLines, writing to defFileOut.
%
%   n = replace_scaps_block_rawlines_to(defFileIn, defFileOut, A, B)
%   n = replace_scaps_block_rawlines_to(defFileIn, defFileOut, A, B, opts)
%
% Inputs:
%   defFileIn   : path to source .def file (string/char)
%   defFileOut  : path to destination .def file (string/char)
%   A, B        : parser-style block structs. A must have .RawLines (non-empty).
%                 B should have .RawLines; if empty but B.Params present, they
%                 will be used to auto-build RawLines (name first, original keys).
%
% Options (all optional):
%   opts.matchTrim    (default = true)    : whitespace-relaxed matching
%   opts.occurrence   (default = 'first') : 'first' or 'all'
%
% Output:
%   nRepl : number of replacements performed (1 if 'first' and found; count if 'all')
%
% Notes:
% - Only the block BODY (RawLines) is replaced. The header line above remains unchanged.
% - If A.RawLines cannot be found, the function errors.
% - If defFileOut equals defFileIn, this behaves like in-place replacement.

    if nargin < 5, opts = struct; end
    if ~isfield(opts, 'matchTrim'),  opts.matchTrim  = true; end
    if ~isfield(opts, 'occurrence'), opts.occurrence = 'first'; end
    if ~ismember(opts.occurrence, {'first','all'})
        error('opts.occurrence must be ''first'' or ''all''.');
    end

    % Validate inputs
    assert(isfield(A,'RawLines') && ~isempty(A.RawLines), ...
        'Block A must have non-empty RawLines to locate it in the file.');
    if ~isfield(B,'RawLines') || isempty(B.RawLines)
        % Try to auto-build from Params/Units/FieldNameMap if provided
        if isfield(B,'Params') && ~isempty(B.Params)
            B = ensureRawLines(B); % build name-first, original keys when possible
        else
            error('Block B has empty RawLines and no Params to build from.');
        end
    end

    % Read input file
    txt   = fileread(defFileIn);
    lines = regexp(txt, '\r\n|\n|\r', 'split')';
    if ~isempty(lines) && strcmp(lines{end}, ""), lines(end) = []; end

    % Locate occurrences of A.RawLines (contiguous span, body-only)
    [starts, ends] = find_all_spans(lines, A.RawLines, opts.matchTrim);
    if isempty(starts)
        error('Could not find A.RawLines in "%s".', defFileIn);
    end
    if strcmp(opts.occurrence,'first')
        starts = starts(1);
        ends   = ends(1);
    end

    % Replace in order (account for index shift)
    nRepl = numel(starts);
    delta = 0;
    for k = 1:nRepl
        s = starts(k) + delta;
        e = ends(k)   + delta;
        lines = [lines(1:s-1); B.RawLines(:); lines(e+1:end)];
        delta = delta + (numel(B.RawLines) - (e - s + 1));
    end

    % Ensure output directory exists
    [outDir, ~, ~] = fileparts(char(defFileOut));
    if ~isempty(outDir) && ~exist(outDir, 'dir')
        mkdir(outDir);
    end

    % Write to output file
    fid = fopen(defFileOut, 'w');
    assert(fid>0, 'Cannot open %s for writing.', defFileOut);
    cleaner = onCleanup(@() fclose(fid));
    fprintf(fid, '%s\n', lines{:});
end

% ==================== helpers ====================

function [starts, ends] = find_all_spans(lines, pattern, matchTrim)
% Return all [start,end] indices where 'pattern' (cellstr) occurs contiguously in 'lines'.
    L  = lines(:);            nL = numel(L);
    P  = pattern(:);          nP = numel(P);
    starts = []; ends = [];
    if nP == 0 || nL < nP, return; end
    if ~matchTrim
        for i = 1:(nL - nP + 1)
            if all(cellfun(@strcmp, L(i:i+nP-1), P))
                starts(end+1) = i; %#ok<AGROW>
                ends(end+1)   = i + nP - 1; %#ok<AGROW>
            end
        end
    else
        norm = @(c) regexprep(strtrim(c), '\s+', ' ');
        Ln = cellfun(norm, L, 'UniformOutput', false);
        Pn = cellfun(norm, P, 'UniformOutput', false);
        for i = 1:(nL - nP + 1)
            if all(cellfun(@strcmp, Ln(i:i+nP-1), Pn))
                starts(end+1) = i; %#ok<AGROW>
                ends(end+1)   = i + nP - 1; %#ok<AGROW>
            end
        end
    end
end

function B = ensureRawLines(B)
% Build RawLines from Params/Units/FieldNameMap with strict conventions:
% - Emit "name : <Name>" first if .Name exists
% - Prefer original keys via FieldNameMap when available
% - Keep existing RawLines order where possible (for keys that still exist)
% - Append any new keys alphabetically
    if ~isfield(B,'Units') || ~isstruct(B.Units), B.Units = struct(); end
    if ~isfield(B,'FieldNameMap') || ~isa(B.FieldNameMap,'containers.Map')
        % identity map if missing
        B.FieldNameMap = containers.Map('KeyType','char','ValueType','char');
        flds = fieldnames(B.Params);
        for ii = 1:numel(flds), B.FieldNameMap(flds{ii}) = flds{ii}; end
    end
    % inverse map: sanitized -> original
    inv = containers.Map('KeyType','char','ValueType','char');
    K = keys(B.FieldNameMap);
    for ii = 1:numel(K)
        ok = K{ii}; sf = B.FieldNameMap(ok); inv(sf) = ok;
    end

    out = {};
    % name first if available
    if isfield(B,'Name') && ~isempty(B.Name)
        out{end+1,1} = sprintf('name : %s', stringify(B.Name));
    end

    fNow = setdiff(fieldnames(B.Params), {'Name'}, 'stable');
    emitted = false(size(fNow));

    % Follow existing RawLines order if available
    if isfield(B,'RawLines') && ~isempty(B.RawLines)
        for r = 1:numel(B.RawLines)
            tok = regexp(B.RawLines{r}, '^(?<key>[^:]+):', 'names', 'once');
            if isempty(tok), continue; end
            origKey = strtrim(tok.key);
            if strcmpi(origKey,'name'), continue; end
            sf = matlab.lang.makeValidName(origKey);
            if isKey(B.FieldNameMap, origKey)
                sf = B.FieldNameMap(origKey);
            end
            idx = find(strcmp(fNow, sf), 1, 'first');
            if ~isempty(idx)
                out{end+1,1} = build_param_line(origKey_for(sf, inv), B.Params.(sf), getUnit(B, sf)); %#ok<AGROW>
                emitted(idx) = true;
            end
        end
    end

    % Append any remaining params alphabetically
    remain = sort(fNow(~emitted));
    for ii = 1:numel(remain)
        sf = remain{ii};
        out{end+1,1} = build_param_line(origKey_for(sf, inv), B.Params.(sf), getUnit(B, sf)); %#ok<AGROW>
    end

    B.RawLines = out;
end

function key = origKey_for(sf, inv)
    if isKey(inv, sf), key = inv(sf); else, key = sf; end
end

function u = getUnit(B, sf)
    if isfield(B,'Units') && isfield(B.Units, sf), u = B.Units.(sf); else, u = ''; end
end

function ln = build_param_line(origKey, val, unit)
    rhs = stringify(val);
    if ~isempty(unit), ln = sprintf('%s : %s [%s]', origKey, rhs, unit);
    else,              ln = sprintf('%s : %s',        origKey, rhs);
    end
end

function s = stringify(v)
    if isnumeric(v)
        v = v(:).';
        if isempty(v), s = ''; else, s = strtrim(sprintf(repmat('%g ',1,numel(v)), v));
        end
    elseif isstring(v) || ischar(v)
        s = char(v);
    else
        try, s = char(string(v)); catch, s = ''; end
    end
end
