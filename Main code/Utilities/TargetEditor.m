function fig = TargetEditor(host)
%TARGETEDITOR Edit a parameter file's targets, and build position lists for them.
%   TARGETEDITOR(MHOST2APP) opens the editor on the parameter file MHost2 has
%   loaded; TARGETEDITOR(MH) takes the internal object directly. Utils > Target
%   Editor passes MHost2 itself.
%
%   Live Parameters stays the place for a quick number change mid-session. This
%   window is for the things that are tedious or error-prone by hand:
%
%   - Position lists. A target's position is a LIST of rows, and every trial
%     picks one at random (gettarg). Typing 8 or 16 evenly spread rows by hand
%     is where mistakes come from, so the Positions tab generates them: a ring
%     of N, a grid, or two lists of values combined either PAIRED BY ROW
%     (x(i) with y(i)) or as ALL COMBINATIONS.
%
%   - Aligned lists across targets. Two targets whose rows must line up (row 7
%     of T1 goes with row 7 of T2) cannot rely on the per-target pick, because
%     gettarg chooses each target's row independently. The task has to pick one
%     row index and apply it to both, which is what the Delay and Memory tasks
%     do: read the full lists from mh.targets, then set
%     mh.trial.targets.<name>.position for each target from that same row. The
%     Pair Targets tab writes the aligned lists, so that enumeration is not
%     done by hand, and reports how many rows there are to index.
%
%   - Color, size, window, speed, direction and an image, for the selected
%     target, each accepting one row or a list of rows.
%
%   Apply changes the loaded session, so the next trial uses them. Save writes
%   the target's mh.addtarg block back into the parameter file (backed up
%   first), which is what makes an edit outlast the session.
%
%   Units. Position and window are in degrees, as the parameter file writes
%   them. Size is held in pixels (deg2pix(...,'size')), so it is shown and
%   entered here in degrees and converted on the way in and out.
%
%   What this window does NOT change: which row a trial picks. That is
%   gettarg's random choice per property, and it is left alone.

mh = resolveMh(host);
hostApp = resolveHostApp(host);    % MHost2 itself, when that is what opened us
paramPath = resolveParamPath(host);

% ---- state shared with the nested callbacks -------------------------------
names    = {};          % target names, as listed
current  = '';          % selected target
pairedOther = '';       % set by the Pair Targets tab: the other target...
pairedRows  = [];       % ...and the aligned list to write into it
loadedSize    = [];     % the selected target's stored size, in pixels
loadedSizeUnits = [0 0];% and what that showed as, so an untouched field is left alone
loadedDegType = '';     % its degreestype when loaded
fig = uifigure('Name', 'Target Editor', 'Position', [100 100 1040 620]);
root = uigridlayout(fig, [2 2], 'RowHeight', {'1x', 34}, ...
    'ColumnWidth', {230, '1x'}, 'RowSpacing', 6);

% ---- left: the target list ------------------------------------------------
leftPanel = uipanel(root, 'Title', 'Targets');
leftPanel.Layout.Row = 1; leftPanel.Layout.Column = 1;
leftGrid = uigridlayout(leftPanel, [2 1], 'RowHeight', {'1x', 60});
targetList = uilistbox(leftGrid, 'Tag', 'targets', 'Items', {}, 'ValueChangedFcn', @(~,~) onSelect());
listBtns = uigridlayout(leftGrid, [2 2], 'Padding', [0 0 0 0], 'RowSpacing', 4);
uibutton(listBtns, 'Text', 'New', 'ButtonPushedFcn', @(~,~) onNew());
uibutton(listBtns, 'Text', 'Duplicate', 'ButtonPushedFcn', @(~,~) onDuplicate());
uibutton(listBtns, 'Text', 'Reload', 'ButtonPushedFcn', @(~,~) refreshList());
uibutton(listBtns, 'Text', 'Revert', 'ButtonPushedFcn', @(~,~) onSelect());

% ---- right: the tabs -----------------------------------------------------
tabs = uitabgroup(root);
tabs.Layout.Row = 1; tabs.Layout.Column = 2;

% Positions ---------------------------------------------------------------
posTab  = uitab(tabs, 'Title', 'Positions');
posGrid = uigridlayout(posTab, [2 2], 'ColumnWidth', {'1x', 320}, 'RowHeight', {26, '1x'});
degTypeDrop = uidropdown(posGrid, 'Tag', 'degreestype', 'Items', {'cartesian', 'polar', 'mm'}, ...
    'Tooltip', ['cartesian rows are [x y] degrees; polar rows are [theta rho]; ' ...
                'mm rows are millimetres on the screen'], ...
    'ValueChangedFcn', @(~,~) updateUnitLabels());
degTypeDrop.Layout.Row = 1; degTypeDrop.Layout.Column = 1;
genNote = uilabel(posGrid, 'Text', 'rows: 0', 'HorizontalAlignment', 'right');
genNote.Layout.Row = 1; genNote.Layout.Column = 2;
posTable = uitable(posGrid, 'Tag', 'positions', 'ColumnName', {'x / theta', 'y / rho'}, ...
    'ColumnEditable', [true true], 'Data', zeros(0, 2));
posTable.Layout.Row = 2; posTable.Layout.Column = 1;
posTable.CellEditCallback = @(~,~) updateRowCount();

genPanel = uipanel(posGrid, 'Title', 'Generate a position list');
genPanel.Layout.Row = 2; genPanel.Layout.Column = 2;
gg = uigridlayout(genPanel, [14 2], 'ColumnWidth', {110, '1x'}, 'RowHeight', repmat({26}, 1, 14));
uilabel(gg, 'Text', 'Ring: count');
ringCount = uieditfield(gg, 'numeric', 'Tag', 'ringCount', 'Value', 8, 'Limits', [1 Inf], 'RoundFractionalValues', 'on');
uilabel(gg, 'Text', 'Ring: radii');
ringRadii = uieditfield(gg, 'text', 'Tag', 'ringRadii', 'Value', '10', 'Tooltip', 'one or more, e.g. 10 20');
uilabel(gg, 'Text', 'Ring: start deg');
ringStart = uieditfield(gg, 'numeric', 'Tag', 'ringStart', 'Value', 0);
ringBtn = uibutton(gg, 'Text', 'Make ring', 'ButtonPushedFcn', @(~,~) onRing());
ringBtn.Layout.Column = [1 2];
uilabel(gg, 'Text', 'x values');
xList = uieditfield(gg, 'text', 'Tag', 'xList', 'Value', '-10 0 10');
uilabel(gg, 'Text', 'y values');
yList = uieditfield(gg, 'text', 'Tag', 'yList', 'Value', '-10 0 10');
uilabel(gg, 'Text', 'combine');
combineDrop = uidropdown(gg, 'Tag', 'combine', 'Items', {'all combinations', 'paired by row'});
listBtn = uibutton(gg, 'Text', 'Make from lists', 'ButtonPushedFcn', @(~,~) onLists());
listBtn.Layout.Column = [1 2];
addCentreBtn = uibutton(gg, 'Text', 'Add [0 0] row', 'ButtonPushedFcn', @(~,~) onAddCentre());
addCentreBtn.Layout.Column = [1 2];
shuffleBtn = uibutton(gg, 'Text', 'Shuffle rows', 'ButtonPushedFcn', @(~,~) onShuffle());
shuffleBtn.Layout.Column = [1 2];
shuffleNote = uilabel(gg, 'Text', 'Shuffling only matters for row-paired lists.', ...
    'WordWrap', 'on', 'FontAngle', 'italic');
shuffleNote.Layout.Column = [1 2];

% Appearance --------------------------------------------------------------
appTab  = uitab(tabs, 'Title', 'Appearance');
ap = uigridlayout(appTab, [8 4], 'ColumnWidth', {110, '1x', 110, '1x'}, ...
    'RowHeight', [repmat({26}, 1, 4), {'1x'}, repmat({26}, 1, 3)]);
sizeWLbl = uilabel(ap, 'Text', 'size W (deg)');
sizeW = uieditfield(ap, 'numeric', 'Tag', 'sizeW', 'Value', 0.5, 'Limits', [0 Inf]);
sizeHLbl = uilabel(ap, 'Text', 'size H (deg)');
sizeH = uieditfield(ap, 'numeric', 'Tag', 'sizeH', 'Value', 0.5, 'Limits', [0 Inf]);
windowLbl = uilabel(ap, 'Text', 'window (deg)');
windowField = uieditfield(ap, 'text', 'Tag', 'window', 'Value', '6', 'Tooltip', 'one value, or a list for a random choice');
uilabel(ap, 'Text', 'shape');
shapeDrop = uidropdown(ap, 'Tag', 'shape', 'Items', {'circle', 'square'}, 'Editable', 'on', ...
    'Tooltip', 'only selects the bounding-rect branch in target.getpos; the task''s own Screen call draws the shape');
uilabel(ap, 'Text', 'image file');
imageField = uieditfield(ap, 'text', 'Tag', 'image', 'Value', '');
imageField.Layout.Column = [2 3];
uibutton(ap, 'Text', 'Browse...', 'ButtonPushedFcn', @(~,~) onBrowseImage());
uilabel(ap, 'Text', 'color rows');
colorTable = uitable(ap, 'Tag', 'colors', 'ColumnName', {'R', 'G', 'B'}, 'ColumnEditable', [true true true], ...
    'Data', zeros(0, 3));
colorTable.Layout.Row = 5; colorTable.Layout.Column = [2 4];
uibutton(ap, 'Text', 'Add color row', 'ButtonPushedFcn', @(~,~) onAddColor());
uibutton(ap, 'Text', 'Pick color...', 'ButtonPushedFcn', @(~,~) onPickColor());
uibutton(ap, 'Text', 'Clear to one row', 'ButtonPushedFcn', @(~,~) onOneColor());

% Motion ------------------------------------------------------------------
motTab = uitab(tabs, 'Title', 'Motion');
mg = uigridlayout(motTab, [4 2], 'ColumnWidth', {140, '1x'}, 'RowHeight', repmat({26}, 1, 4));
uilabel(mg, 'Text', 'speed (deg/s)');
speedField = uieditfield(mg, 'text', 'Tag', 'speed', 'Value', '0');
uilabel(mg, 'Text', 'direction (deg)');
dirField = uieditfield(mg, 'text', 'Tag', 'direction', 'Value', '90');
motNote = uilabel(mg, 'Text', ['A non-zero speed makes getpos move the target from its ' ...
    'position along direction. Lists give a random choice per trial.'], 'WordWrap', 'on');
motNote.Layout.Row = 3; motNote.Layout.Column = [1 2];

% Pair targets ------------------------------------------------------------
pairTab = uitab(tabs, 'Title', 'Pair Targets');
pg = uigridlayout(pairTab, [7 2], 'ColumnWidth', {160, '1x'}, ...
    'RowHeight', [repmat({26}, 1, 4), {'1x'}, {26}]);
pairNote = uilabel(pg, 'Text', ['Row k of this target must go with row k of another one. ' ...
    'Pick the other target, then expand both to every combination of their current rows. ' ...
    'Both lists come out the same length. gettarg picks each target''s row ' ...
    'independently, so the task itself chooses one index and applies it to both, ' ...
    'setting mh.trial.targets.<name>.position for each from the same row.'], ...
    'WordWrap', 'on');
pairNote.Layout.Row = 1; pairNote.Layout.Column = [1 2];
uilabel(pg, 'Text', 'pair with');
pairDrop = uidropdown(pg, 'Tag', 'pairWith', 'Items', {''});
uilabel(pg, 'Text', 'result');
pairResult = uilabel(pg, 'Text', '(nothing built yet)');
pairBtn = uibutton(pg, 'Text', 'Build aligned lists', 'ButtonPushedFcn', @(~,~) onPair());
pairBtn.Layout.Row = 4; pairBtn.Layout.Column = [1 2];
pairPreview = uitextarea(pg, 'Editable', 'off', 'Value', {''});
pairPreview.Layout.Row = 5; pairPreview.Layout.Column = [1 2];

% ---- bottom bar ----------------------------------------------------------
bar = uigridlayout(root, [1 5], 'ColumnWidth', {'1x', 150, 190, 110, 90}, 'Padding', [0 0 0 0]);
bar.Layout.Row = 2; bar.Layout.Column = [1 2];
statusLbl = uilabel(bar, 'Tag', 'status', 'Text', '');
uibutton(bar, 'Text', 'Apply to session', 'ButtonPushedFcn', @(~,~) onApply());
uibutton(bar, 'Text', 'Save to parameter file', 'ButtonPushedFcn', @(~,~) onSave());
uibutton(bar, 'Text', 'Open file...', 'ButtonPushedFcn', @(~,~) onPickParamFile());
uibutton(bar, 'Text', 'Close', 'ButtonPushedFcn', @(~,~) delete(fig));

refreshList();
if nargout == 0, clear fig; end

% =========================================================================
% selection and loading
% =========================================================================
    function refreshList()
        names = fieldnames(mh.targets);
        targetList.Items = names;
        pairDrop.Items = names;
        if isempty(names)
            say('This parameter file declares no targets.');
            return
        end
        if ~ismember(current, names), current = names{1}; end
        targetList.Value = current;
        onSelect();
    end

    function onSelect()
        if isempty(targetList.Items), return, end
        current = targetList.Value;
        t = mh.targets.(current);
        degTypeDrop.Value = normaliseDegType(t.degreestype);
        posTable.Data = numericRows(t.position, 2);
        colorTable.Data = numericRows(t.color, 3);
        updateUnitLabels();
        [w, h] = sizeInUnits(t.size, degTypeDrop.Value);
        sizeW.Value = w; sizeH.Value = h;
        loadedSize = t.size; loadedSizeUnits = [w h]; loadedDegType = degTypeDrop.Value;
        windowField.Value = listToText(t.window);
        speedField.Value = listToText(t.speed);
        dirField.Value = listToText(t.direction);
        if ischar(t.shape) || isstring(t.shape), shapeDrop.Value = char(t.shape); end
        if ischar(t.image) || isstring(t.image), imageField.Value = char(t.image); else, imageField.Value = ''; end
        updateRowCount();
        say(sprintf('%s loaded.', current));
    end

    function updateUnitLabels()
        % mm targets are millimetres on the screen, not degrees of visual
        % angle: checkeye measures their window with 'mmsize' and applies no
        % eccentricity gain, so saying "deg" here would be wrong.
        if strcmpi(degTypeDrop.Value, 'mm')
            posTable.ColumnName = {'x (mm)', 'y (mm)'};
            sizeWLbl.Text = 'size W (mm)'; sizeHLbl.Text = 'size H (mm)';
            windowLbl.Text = 'window (mm)';
        elseif strcmpi(degTypeDrop.Value, 'polar')
            posTable.ColumnName = {'theta (deg)', 'rho (deg)'};
            sizeWLbl.Text = 'size W (deg)'; sizeHLbl.Text = 'size H (deg)';
            windowLbl.Text = 'window (deg)';
        else
            posTable.ColumnName = {'x (deg)', 'y (deg)'};
            sizeWLbl.Text = 'size W (deg)'; sizeHLbl.Text = 'size H (deg)';
            windowLbl.Text = 'window (deg)';
        end
    end

    function updateRowCount()
        genNote.Text = sprintf('rows: %d', size(posTable.Data, 1));
    end

% =========================================================================
% position generators
% =========================================================================
    function onRing()
        radii = parseList(ringRadii.Value);
        n = ringCount.Value;
        if isempty(radii) || n < 1
            say('Ring needs a count of 1 or more and at least one radius.'); return
        end
        angles = ringStart.Value + (0:n-1)' * (360 / n);
        rows = zeros(0, 2);
        for k = 1:numel(radii)
            if strcmpi(degTypeDrop.Value, 'polar')
                rows = [rows; angles, repmat(radii(k), n, 1)]; %#ok<AGROW>
            else
                rows = [rows; radii(k) * cosd(angles), radii(k) * sind(angles)]; %#ok<AGROW>
            end
        end
        posTable.Data = rows;
        updateRowCount();
        say(sprintf('Ring: %d rows (%d around, %d radii), in %s.', ...
            size(rows, 1), n, numel(radii), degTypeDrop.Value));
    end

    function onLists()
        xs = parseList(xList.Value);
        ys = parseList(yList.Value);
        if isempty(xs) || isempty(ys), say('Give both an x list and a y list.'); return, end
        if strcmp(combineDrop.Value, 'paired by row')
            if numel(xs) ~= numel(ys)
                say(sprintf('Paired by row needs equal lengths: %d x values, %d y values.', ...
                    numel(xs), numel(ys)));
                return
            end
            rows = [xs(:), ys(:)];
        else
            [gx, gy] = ndgrid(xs, ys);
            rows = [gx(:), gy(:)];
        end
        posTable.Data = rows;
        updateRowCount();
        say(sprintf('%s: %d rows.', combineDrop.Value, size(rows, 1)));
    end

    function onAddCentre()
        posTable.Data = [[0 0]; numericRows(posTable.Data, 2)];
        updateRowCount();
        say('Added a [0 0] row at the top.');
    end

    function onShuffle()
        rows = numericRows(posTable.Data, 2);
        if size(rows, 1) < 2, return, end
        posTable.Data = rows(randperm(size(rows, 1)), :);
        say('Rows shuffled. Note this changes nothing about how a trial picks a row.');
    end

% =========================================================================
% appearance helpers
% =========================================================================
    function onAddColor()
        colorTable.Data = [numericRows(colorTable.Data, 3); [1 1 1]];
    end

    function onOneColor()
        rows = numericRows(colorTable.Data, 3);
        if isempty(rows), rows = [1 1 1]; end
        colorTable.Data = rows(1, :);
    end

    function onPickColor()
        try
            rows = numericRows(colorTable.Data, 3);
            seed = [1 1 1]; if ~isempty(rows), seed = min(max(rows(1, :), 0), 1); end
            picked = uisetcolor(seed, 'Target color');
            if isequal(picked, 0) || isempty(picked), return, end
            if isempty(rows), colorTable.Data = picked;
            else, rows(1, :) = picked; colorTable.Data = rows; end
        catch pickErr
            say(['No color picker here: type the numbers instead (' pickErr.message ').']);
        end
    end

    function onBrowseImage()
        [f, p] = uigetfile({'*.png;*.jpg;*.jpeg;*.bmp;*.tif', 'Images'}, 'Pick an image');
        if isequal(f, 0), return, end
        imageField.Value = fullfile(p, f);
        say('Image set. gettarg sends it to the renderer as a texture when the trial starts.');
    end

% =========================================================================
% pairing across two targets
% =========================================================================
    function onPair()
        other = pairDrop.Value;
        if isempty(other) || strcmp(other, current)
            say('Pick a different target to pair with.'); return
        end
        a = numericRows(posTable.Data, 2);
        b = numericRows(mh.targets.(other).position, 2);
        if isempty(a) || isempty(b), say('Both targets need at least one row.'); return, end
        na = size(a, 1); nb = size(b, 1);
        idxA = repelem((1:na)', nb, 1);
        idxB = repmat((1:nb)', na, 1);
        alignedA = a(idxA, :);
        alignedB = b(idxB, :);
        posTable.Data = alignedA;
        updateRowCount();
        pairedOther = other;
        pairedRows  = alignedB;
        pairResult.Text = sprintf('%d rows each (%d x %d)', na * nb, na, nb);
        lines = {sprintf('%s and %s now have %d aligned rows.', current, other, na * nb), ...
                 sprintf('The task picks one index in 1..%d and applies it to both.', na * nb), ...
                 '', 'row   this target        paired target'};
        for k = 1:min(na * nb, 24)
            lines{end+1} = sprintf('%3d   [%7.2f %7.2f]   [%7.2f %7.2f]', ...
                k, alignedA(k, 1), alignedA(k, 2), alignedB(k, 1), alignedB(k, 2)); %#ok<AGROW>
        end
        if na * nb > 24, lines{end+1} = sprintf('... and %d more', na * nb - 24); end
        pairPreview.Value = lines;
        say(sprintf(['Built %d aligned rows. Apply writes this target; the paired list for %s ' ...
            'is written at the same time.'], na * nb, other));
    end

% =========================================================================
% apply and save
% =========================================================================
    function onApply()
        if isempty(current), return, end
        try
            t = mh.targets.(current);
            t.position    = numericRows(posTable.Data, 2);
            t.degreestype = degTypeDrop.Value;
            t.color       = numericRows(colorTable.Data, 3);
            % Size is the one property that converts, and deg2pix floors to
            % whole pixels: a 5 mm size stores as 7 px and reads back as
            % 4.41 mm, so converting an untouched field would shrink the target
            % a little on every Apply. Only convert when the number actually
            % changed, or when the units it is written in changed.
            if isequal([sizeW.Value sizeH.Value], loadedSizeUnits) ...
                    && strcmp(degTypeDrop.Value, loadedDegType) && ~isempty(loadedSize)
                t.size = loadedSize;
            else
                t.size = deg2pix([sizeW.Value sizeH.Value], sizeMode(degTypeDrop.Value));
            end
            t.window      = parseList(windowField.Value);
            t.speed       = parseList(speedField.Value);
            t.direction   = parseList(dirField.Value);
            t.shape       = shapeDrop.Value;
            t.image       = imageField.Value;
            mh.targets.(current) = t;
            extra = '';
            if ~isempty(pairedOther) && ~isempty(pairedRows)
                pt = mh.targets.(pairedOther);
                pt.position = pairedRows;
                mh.targets.(pairedOther) = pt;
                extra = sprintf(' and its paired list for %s', pairedOther);
                syncLiveTable(pairedOther);
            end
            loadedSize = t.size; loadedDegType = degTypeDrop.Value;
            [lw, lh] = sizeInUnits(t.size, degTypeDrop.Value);
            loadedSizeUnits = [lw lh];
            sizeW.Value = lw; sizeH.Value = lh;
            synced = syncLiveTable(current);
            note = '';
            if ~synced
                note = [' Live Parameters was not reachable, so position, degrees type, ' ...
                    'window, size, speed and direction may be overwritten at the next trial.'];
            end
            say(sprintf('Applied %s%s to the loaded session. Not saved to the file yet.%s', ...
                current, extra, note));
        catch applyErr
            uialert(fig, applyErr.message, 'Could not apply');
        end
    end

    function onPickParamFile()
        [f, p] = uigetfile({'*.m', 'Parameter files'}, 'Pick the parameter file');
        if isequal(f, 0), return, end
        paramPath = fullfile(p, f);
        say(['Parameter file: ' paramPath]);
    end

    function onSave()
        if isempty(current), return, end
        if isempty(paramPath) || ~isfile(paramPath)
            say('No parameter file known. Use "Open file..." to point at it.'); return
        end
        toWrite = {current};
        if ~isempty(pairedOther), toWrite{end+1} = pairedOther; end
        % Writing a parameter file a session depends on is not something to do
        % by a stray click, so name the file and default to Cancel.
        choice = uiconfirm(fig, sprintf(['Rewrite the mh.addtarg block for %s in\n\n%s\n\n' ...
            'The file is copied to a .bak_ first, and every other line is left as it is. ' ...
            'There are throwaway parameters in Main code/samples to try this on.'], ...
            strjoin(toWrite, ' and '), paramPath), 'Save to parameter file', ...
            'Options', {'Rewrite the file', 'Cancel'}, 'DefaultOption', 2, 'CancelOption', 2);
        if ~strcmp(choice, 'Rewrite the file'), say('Nothing written.'); return, end
        onApply();
        try
            backup = [paramPath '.bak_' char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'))];
            copyfile(paramPath, backup);
            txt = fileread(paramPath);
            for k = 1:numel(toWrite)
                txt = replaceTargetBlock(txt, toWrite{k}, targetBlockText(mh.targets.(toWrite{k}), toWrite{k}));
            end
            fid = fopen(paramPath, 'w');
            if fid < 0, error('TargetEditor:write', 'Cannot write %s', paramPath); end
            fwrite(fid, txt);
            fclose(fid);
            say(sprintf('Wrote %s to %s (backup: %s).', strjoin(toWrite, ' and '), ...
                paramPath, backup));
        catch saveErr
            uialert(fig, saveErr.message, 'Could not save');
        end
    end

    function ok = syncLiveTable(name)
        % Run_Experiment re-reads Live Parameters' Targets table at the top of
        % every trial and writes position, degreestype, window, size, speed and
        % direction back over mh.targets. An edit made only here is therefore
        % undone by the next trial, so the table is kept in step with it. The
        % cells are built exactly as MHost2 builds them, since MHost2 parses
        % them back with eval and str2num.
        ok = false;
        try
            tbl = hostApp.LiveParameters.TargetsTable;
            data = tbl.Data;
            if isempty(data), data = cell(0, 7); end
            row = liveTableCells(mh.targets.(name), name);
            k = find(strcmp(data(:, 1), name), 1);
            if isempty(k)
                data(end+1, 1:numel(row)) = row;
            else
                data(k, 1:numel(row)) = row;
            end
            tbl.Data = data;
            mh.targtable = data;
            ok = true;
        catch
        end
    end

    function say(msg)
        statusLbl.Text = msg;
        drawnow limitrate;
    end
end

% =========================================================================
% helpers with no access to the window's state
% =========================================================================
function mh = resolveMh(host)
if nargin < 1 || isempty(host)
    error('TargetEditor:noHost', 'Pass MHost2 (Utils > Target Editor does) or an internal object.');
end
if isa(host, 'internal')
    mh = host;
elseif isfield(host, 'mhpass') || isprop(host, 'mhpass')
    mh = host.mhpass;
else
    error('TargetEditor:noHost', 'Expected MHost2 or an internal object, got %s.', class(host));
end
if ~isa(mh, 'internal')
    error('TargetEditor:noHost', 'That host carries no internal object.');
end
end

function p = resolveParamPath(host)
p = '';
try
    if isfield(host, 'ParameterFile') || isprop(host, 'ParameterFile')
        p = host.ParameterFile.Value;
    end
catch
end
end

function s = normaliseDegType(v)
% Keep the type the target actually has. 'mm' is a real one: checkeye and
% checkcursor branch on it and target.getpos hands it to deg2pix, so folding it
% into 'cartesian' would move the target. MHost2's Live Parameters writeback
% accepts cart, cartesian, pol, polar and mm, and rejects anything else.
s = 'cartesian';
if ischar(v) || isstring(v)
    v = lower(strtrim(char(v)));
    if strcmp(v, 'mm')
        s = 'mm';
    elseif startsWith(v, 'pol')
        s = 'polar';
    end
end
end

function m = sizeMode(degType)
% Size is stored in pixels. Degree targets convert it as an angle ('size'),
% mm targets as a physical extent ('mmsize').
m = 'size';
if strcmpi(degType, 'mm'), m = 'mmsize'; end
end

function [w, h] = sizeInUnits(sizePix, degType)
% The stored pixel size, back in whichever unit this target is written in.
w = 0; h = 0;
try
    if numel(sizePix) >= 4
        d = pix2deg(reshape(sizePix(3:4), 1, 2), sizeMode(degType));
        w = d(1); h = d(2);
    end
catch
end
end

function rows = numericRows(v, width)
% v as an N-by-width double, whatever shape it arrived in.
rows = zeros(0, width);
if isempty(v), return, end
if iscell(v), v = cell2mat(v); end
v = double(v);
if size(v, 2) == width
    rows = v;
elseif numel(v) == width
    rows = reshape(v, 1, width);
end
end

function row = liveTableCells(t, name)
% One Targets-table row, in MHost2's format: position/window/speed/direction
% are rows joined with ';', size is degrees with no trailing ';'.
row = {name, joinRows(numericRows(t.position, 2)), normaliseDegType(t.degreestype), ...
       joinRows(numericRows(t.window, 1)), '', joinRows(numericRows(t.speed, 1)), ...
       joinRows(numericRows(t.direction, 1))};
% MHost2's writeback always reads this cell with deg2pix(...,'size'),
% whatever the target's type, so write the value that reads back unchanged
% rather than the millimetres the editor shows for an mm target.
[w, h] = sizeInUnits(t.size, 'cartesian');
row{5} = num2str([w h]);
end

function s = joinRows(m)
% Rows joined with ';', as MHost2 writes them, but at full double precision.
% MHost2's own builder uses plain num2str, which keeps about five significant
% digits: enough for a hand-typed 10, not for a generated 10*cosd(45), which
% would come back from the next trial's eval as a slightly different position.
s = '';
for i = 1:size(m, 1)
    s = [s strtrim(sprintf('%.12g ', m(i, :))) ';']; %#ok<AGROW>
end
end

function app = resolveHostApp(host)
% The MHost2 app, when that is the host; empty when an internal was passed.
app = [];
try
    if ~isa(host, 'internal') && (isfield(host, 'LiveParameters') || isprop(host, 'LiveParameters'))
        app = host;
    end
catch
end
end

function v = parseList(txt)
% "10 20" / "[10 20]" / "0:45:315" -> a column of doubles. Empty when unusable.
v = [];
if isnumeric(txt), v = txt(:); return, end
s = strtrim(char(txt));
if isempty(s), return, end
try
    % strip any brackets the value was pasted with, then eval so a range like
    % 0:45:315 works, which is how the parameter files write them
    val = eval(['[' regexprep(s, '[\[\]]', '') ']']);
    if isnumeric(val) && all(isfinite(val(:))), v = val(:); end
catch
end
end

function s = listToText(v)
if isempty(v), s = ''; return, end
v = double(v);
s = strtrim(sprintf('%g ', v(:)'));
end

function s = matrixText(m)
% [10 0;-10 0] as parameter-file source.
if isempty(m), s = '[]'; return, end
rowTxt = cell(1, size(m, 1));
for i = 1:size(m, 1)
    rowTxt{i} = strtrim(sprintf('%g ', m(i, :)));
    rowTxt{i} = regexprep(rowTxt{i}, '\s+', ' ');
end
s = ['[' strjoin(rowTxt, ';') ']'];
end

function s = targetBlockText(t, name)
% The mh.addtarg call for this target, in the parameter files' own layout.
degType = normaliseDegType(t.degreestype);
[w, h] = sizeInUnits(t.size, degType);
parts = {sprintf('mh.addtarg(''%s'',...', name)
         sprintf('    ''position'',%s,...', matrixText(numericRows(t.position, 2)))
         sprintf('    ''size'',deg2pix([%g %g],''%s''),...', w, h, sizeMode(degType))
         sprintf('    ''window'', %s,...', matrixText(numericRows(t.window, 1)))
         sprintf('    ''color'', %s,...', matrixText(numericRows(t.color, 3)))
         sprintf('    ''shape'',''%s'',...', char(t.shape))};
if ~isempty(t.speed) && any(double(t.speed) ~= 0)
    parts{end+1} = sprintf('    ''speed'', %s,...', matrixText(numericRows(t.speed, 1)));
    parts{end+1} = sprintf('    ''direction'', %s,...', matrixText(numericRows(t.direction, 1)));
end
if ~isempty(t.image)
    parts{end+1} = sprintf('    ''image'',''%s'',...', char(t.image));
end
parts{end+1} = sprintf('    ''degreestype'',''%s'');', degType);
s = strjoin(parts, newline);
end

function txt = replaceTargetBlock(txt, name, block)
% Swap this target's mh.addtarg call for BLOCK, leaving the rest of the file
% byte for byte. Appends the block when the file does not declare it yet.
[startIdx, stopIdx] = findTargetBlock(txt, name);
if isempty(startIdx)
    sep = newline;
    if ~endsWith(txt, newline), sep = [newline newline]; end
    txt = [txt sep block newline];
    return
end
txt = [txt(1:startIdx-1) block txt(stopIdx+1:end)];
end

function [startIdx, stopIdx] = findTargetBlock(txt, name)
% The span of mh.addtarg('NAME', ... ); including the closing semicolon.
startIdx = []; stopIdx = [];
pat = ['mh\.addtarg\(\s*''' regexptranslate('escape', name) '''\s*,'];
hit = regexp(txt, pat, 'once');
if isempty(hit), return, end
% walk forward, counting parentheses, ignoring quoted text and comments
depth = 0; i = hit; n = numel(txt); inStr = false; inComment = false;
while i <= n
    c = txt(i);
    if inComment
        if c == newline, inComment = false; end
    elseif inStr
        if c == ''''
            if i < n && txt(i+1) == '''', i = i + 1; else, inStr = false; end
        end
    else
        switch c
            case '''', inStr = true;
            case '%',  inComment = true;
            case '(',  depth = depth + 1;
            case ')'
                depth = depth - 1;
                if depth == 0
                    stopIdx = i;
                    if i < n && txt(i+1) == ';', stopIdx = i + 1; end
                    startIdx = hit;
                    return
                end
        end
    end
    i = i + 1;
end
end
