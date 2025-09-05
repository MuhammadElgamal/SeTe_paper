function [layersC, srhC, frontC, backC, nextC] = parse_scaps_blocks(defFile, verbose)
%PARSE_SCAPS_BLOCKS_SPLIT Parse selected SCAPS .def blocks into 5 cell arrays.
% Targets (case/space-insensitive):
%   layer
%   srh recombination / srhcombination / srhrecombination
%   front contact / frontcontact
%   back contact  / backcontact
%   next
%
% Usage:
%   [layersC, srhC, frontC, backC, nextC] = parse_scaps_blocks_split("example CdTe_modified.def");
%   [layersC, srhC, frontC, backC, nextC] = parse_scaps_blocks_split("example CdTe_modified.def", true); % verbose
%
% Each cell array contains structs with fields:
%   .Type          : 'LAYER' | 'SRH' | 'FRONT' | 'BACK' | 'NEXT'
%   .Name          : value of 'name : ...' inside the block ('' if absent)
%   .Params        : struct of parsed parameters (sanitized fieldnames)
%   .Units         : struct of units for each parameter (same fieldnames as Params)
%   .FieldNameMap  : containers.Map(originalKey -> sanitized MATLAB fieldname)
%   .RawLines      : cellstr of the raw lines inside this block

    if nargin < 2, verbose = false; end

    txt   = fileread(defFile);
    lines = regexp(txt, '\r\n|\n|\r', 'split')';
    n     = numel(lines);

    % ---- Header detectors (robust to spacing/case/variants) ----
    is_layer = @(s) ~isempty(regexpi(strtrim(s), '^layer$', 'once'));
    is_srh   = @(s) ~isempty(regexpi(strtrim(s), '^(srh\s*recombination|srh\s*combination|srhrecombination|srhcombination)$', 'once'));
    is_front = @(s) ~isempty(regexpi(strtrim(s), '^(front\s*contact|frontcontact)$', 'once'));
    is_back  = @(s) ~isempty(regexpi(strtrim(s), '^(back\s*contact|backcontact)$', 'once'));
    is_next  = @(s) ~isempty(regexpi(strtrim(s), '^next$', 'once'));

    % Any header that delimits a block (includes all known headers)
    is_any_header = @(s) ~isempty(regexpi(strtrim(s), ...
        ['^(layer|' ...
           'srh\s*recombination|srh\s*combination|srhrecombination|srhcombination|' ...
           'front\s*contact|frontcontact|' ...
           'back\s*contact|backcontact|' ...
           'interface\s*properties|' ...
           'working\s*point|' ...
           'convergence|' ...
           'next)$'], 'once'));

    % Map header line → normalized type ('' if not target)
    kind_of = @(s) iff(is_layer(s),'LAYER', ...
                   iff(is_srh(s),'SRH', ...
                   iff(is_front(s),'FRONT', ...
                   iff(is_back(s),'BACK', ...
                   iff(is_next(s),'NEXT','')))));

    % Output cell arrays
    layersC = {};
    srhC    = {};
    frontC  = {};
    backC   = {};
    nextC   = {};

    i = 1;
    while i <= n
        L = strtrim(lines{i});
        kind = kind_of(L);

        if ~isempty(kind)
            if verbose, fprintf('[parse] Found %s at line %d\n', kind, i); end

            i = i + 1; % skip header line
            [blkLines, i] = collectBlock(lines, i, is_any_header);

            [paramsS, blockName, fmap, unitsS] = parseBlockCommon(blkLines);

            B.Type         = kind;
            B.Name         = blockName;
            B.Params       = paramsS;
            B.Units        = unitsS;
            B.FieldNameMap = fmap;
            B.RawLines     = blkLines;

            switch kind
                case 'LAYER', layersC{end+1} = B; %#ok<AGROW>
                case 'SRH',   srhC{end+1}    = B; %#ok<AGROW>
                case 'FRONT', frontC{end+1}  = B; %#ok<AGROW>
                case 'BACK',  backC{end+1}   = B; %#ok<AGROW>
                case 'NEXT',  nextC{end+1}   = B; %#ok<AGROW>
            end
            continue
        end

        i = i + 1; % advance
    end

    if verbose
        fprintf('[parse] Blocks found — LAYER:%d  SRH:%d  FRONT:%d  BACK:%d  NEXT:%d\n', ...
            numel(layersC), numel(srhC), numel(frontC), numel(backC), numel(nextC));
    end
end

% ==================== helpers ====================

function [block, idxOut] = collectBlock(lines, idxStart, is_header_fn)
% Collect lines until the next header line (as defined by is_header_fn).
    block = {};
    i = idxStart;
    n = numel(lines);
    while i <= n
        L = strtrim(lines{i});
        if is_header_fn(L) && ~isempty(block)
            break
        end
        block{end+1,1} = lines{i}; %#ok<AGROW>
        i = i + 1;
    end
    idxOut = i; % position of next header (or n+1)
end

function [S, blockName, fieldMap, unitsS] = parseBlockCommon(blockLines)
% Parse a generic parameter block into Params/Units and capture Name.
    S = struct();
    unitsS = struct();
    fieldMap = containers.Map('KeyType','char','ValueType','char');
    blockName = '';

    for k = 1:numel(blockLines)
        raw = blockLines{k};
        if ~contains(raw, ':'); continue; end

        tokens = regexp(raw, '^(?<key>[^:]+):\s*(?<rest>.*)$', 'names', 'once');
        if isempty(tokens); continue; end

        origKey = strtrim(tokens.key);
        rest    = strtrim(tokens.rest);

        % Unit = last [ ... ] on the line (if present)
        unit = '';
        unitMatches = regexp(rest, '\[(?<u>[^\]]+)\](?!.*\[[^\]]+\])', 'names', 'once');
        if ~isempty(unitMatches)
            unit = strtrim(unitMatches.u);
            rest = strtrim(regexprep(rest, '\[[^\]]+\](?!.*\[[^\]]+\])', ''));
        end

        % Strip parenthetical comments
        restNoParen = strtrim(regexprep(rest, '\([^)]*\)', ''));

        % Parse numeric/mixed value
        val = parseValue(restNoParen);

        % Sanitize field name (avoid collisions with our meta fields)
        fld = matlab.lang.makeValidName(strtrim(origKey));
        reserved = {'FieldNameMap','Units','RawLines','Name','SRH','Params','Type'};
        if any(strcmp(fld, reserved))
            fld = [fld '_param'];
        end

        % Assign
        S.(fld) = val;
        if ~isempty(unit)
            unitsS.(fld) = unit;
        else
            unitsS.(fld) = '';
        end
        fieldMap(origKey) = fld;

        % Capture "name : ..." if present
        if isempty(blockName) && strcmpi(strtrim(origKey), 'name')
            if ischar(val)
                blockName = strtrim(val);
            elseif isnumeric(val)
                blockName = sprintf('%g', val);
            end
        end
    end
end

function val = parseValue(strVal)
% Return double (scalar/row) if all tokens numeric, else trimmed char.
    if isempty(strVal)
        val = '';
        return
    end
    parts = regexp(strVal, '\s+', 'split');
    parts = parts(~cellfun('isempty', parts));

    nums  = nan(1, numel(parts));
    isNum = false(1, numel(parts));
    for ii = 1:numel(parts)
        tok = parts{ii};
        if ~isempty(regexp(tok, '^[+-]?(\d+(\.\d*)?|\.\d+)([eE][+-]?\d+)?$', 'once'))
            nums(ii)  = str2double(tok);
            isNum(ii) = ~isnan(nums(ii));
        end
    end

    if ~isempty(isNum) && all(isNum)
        val = nums;
        if numel(nums) == 1, val = nums(1); end
    else
        val = strtrim(regexprep(strVal, '\s+', ' '));
    end
end

function out = iff(cond, a, b)
% Simple inline ternary helper (avoids [] indexing issues).
    if cond, out = a; else, out = b; end
end
