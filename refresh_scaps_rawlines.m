function blocksOut = refresh_scaps_rawlines(blocksIn)
%REFRESH_SCAPS_RAWLINES Rebuild RawLines from Params/Units/FieldNameMap.
% Strict behavior:
%   - Keep row order from existing RawLines whenever possible.
%   - Always emit "name : <Name>" FIRST if .Name exists (never omit).
%   - Always prefer original keys via FieldNameMap when available.
%
% Works for one block struct or a cell array of blocks (layer, srh, front,
% back, next). Updates each element's .RawLines to reflect current .Params.
%
% Example:
%   layersC{1}.Params.d = 3e-6;
%   layersC = refresh_scaps_rawlines(layersC);

    if iscell(blocksIn)
        blocksOut = blocksIn;
        for i = 1:numel(blocksIn)
            blocksOut{i} = refresh_one(blocksIn{i});
        end
    elseif isstruct(blocksIn)
        blocksOut = refresh_one(blocksIn);
    else
        error('blocksIn must be a struct or a cell array of structs.');
    end
end

%------------------ helpers ------------------%
function B = refresh_one(B)
    % Guards
    if ~isfield(B, 'Units') || ~isstruct(B.Units), B.Units = struct(); end
    if ~isfield(B, 'Params') || isempty(B.Params)
        % Still emit name first if present
        if isfield(B,'Name') && ~isempty(B.Name)
            B.RawLines = {sprintf('name : %s', stringify(B.Name))};
        else
            B.RawLines = {};
        end
        return
    end
    if ~isfield(B, 'FieldNameMap') || ~isa(B.FieldNameMap, 'containers.Map')
        % Build identity map (orig==sanitized) so we can still print nice keys
        B.FieldNameMap = containers.Map('KeyType','char','ValueType','char');
        flds = fieldnames(B.Params);
        for ii = 1:numel(flds)
            B.FieldNameMap(flds{ii}) = flds{ii}; %#ok<AGROW>
        end
    end

    % Invert map: sanitized -> original (for pretty printing of appended keys)
    inv = containers.Map('KeyType','char','ValueType','char');
    K = keys(B.FieldNameMap);
    for ii = 1:numel(K)
        orig = K{ii}; san = B.FieldNameMap(orig);
        inv(san) = orig; %#ok<AGROW>
    end

    % Current parameter fields (don't allow a 'Name' field inside Params)
    fNow = setdiff(fieldnames(B.Params), {'Name'}, 'stable');
    emitted = false(size(fNow));
    out = {};

    % (1) ALWAYS emit name first if available
    if isfield(B,'Name') && ~isempty(B.Name)
        out{end+1,1} = sprintf('name : %s', stringify(B.Name)); %#ok<AGROW>
    end

    % (2) Keep row order from existing RawLines (skip any "name :" lines)
    if isfield(B,'RawLines') && ~isempty(B.RawLines)
        for r = 1:numel(B.RawLines)
            tok = regexp(B.RawLines{r}, '^(?<key>[^:]+):', 'names', 'once');
            if isempty(tok), continue; end
            origKey = strtrim(tok.key);
            if strcmpi(origKey,'name'), continue; end  % we already emitted name first

            % Resolve sanitized fieldname using original keys (always use map)
            if isKey(B.FieldNameMap, origKey)
                sf = B.FieldNameMap(origKey);
            else
                sf = matlab.lang.makeValidName(origKey);
            end

            % If the field still exists, emit it now
            idx = find(strcmp(fNow, sf), 1, 'first');
            if ~isempty(idx)
                out{end+1,1} = build_param_line(origKey, B.Params.(sf), getUnit(B, sf)); %#ok<AGROW>
                emitted(idx) = true;
            end
        end
    end

    % (3) Emit any remaining (new) fields, using original keys when available
    remain = fNow(~emitted);
    remain = sort(remain); % deterministic
    for ii = 1:numel(remain)
        sf = remain{ii};
        if isKey(inv, sf), origKey = inv(sf); else, origKey = sf; end
        out{end+1,1} = build_param_line(origKey, B.Params.(sf), getUnit(B, sf)); %#ok<AGROW>
    end

    % Store back
    B.RawLines = out;
end

function u = getUnit(B, sf)
    if isfield(B,'Units') && isfield(B.Units, sf)
        u = B.Units.(sf);
    else
        u = '';
    end
end

function ln = build_param_line(origKey, val, unit)
    rhs = stringify(val);
    if ~isempty(unit)
        ln = sprintf('%s : %s [%s]', origKey, rhs, unit);
    else
        ln = sprintf('%s : %s', origKey, rhs);
    end
end

function s = stringify(v)
    if isnumeric(v)
        v = v(:).';
        if isempty(v)
            s = '';
        else
            fmt = repmat('%g ', 1, numel(v));
            s = strtrim(sprintf(fmt, v));
        end
    elseif isstring(v) || ischar(v)
        s = char(v);
    else
        try, s = char(string(v)); catch, s = ''; end
    end
end
