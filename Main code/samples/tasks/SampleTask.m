function [mh]=SampleTask(mh)
% Sample task for SampleParameters.m. Fixate Tfix, then reach to T1.
% Minimal on purpose: it is here to be loaded and validated, not to run an
% experiment. Mirrors the structure of the tasks in "unused tasks".
if ~mh.trialstarted
    mh.gettarg('Tfix');
    mh.gettarg('T1');
    mh.getint('Tfix_Reach');
    mh.getint('Tfix_Hold');
    mh.getint('T1_Reach');
    mh.getint('T1_Hold');
    mh.starttrial
    mh.setstate('Tfix_Reach');
end

if mh.checkstate('Tfix_Reach')
    mh.Screen('FillOval', mh, mh.trialtarg('Tfix','getcolor'), mh.trialtarg('Tfix','getpos'));
    if mh.checkint('Tfix_Reach','Tfix_Reach') && ~mh.checkeye('Tfix')
        % waiting for the eye to arrive
    elseif ~mh.checkeye('Tfix')
        mh.stoptrial(0);
    else
        mh.setstate('Tfix_Hold');
    end
    mh.endstate;
end

if mh.checkstate('Tfix_Hold')
    mh.Screen('FillOval', mh, mh.trialtarg('Tfix','getcolor'), mh.trialtarg('Tfix','getpos','continue'));
    if mh.checkint('Tfix_Hold','Tfix_Hold') && mh.checkeye('Tfix')
        % holding
    elseif ~mh.checkeye('Tfix')
        mh.stoptrial(0);
    else
        mh.setstate('T1_Reach');
    end
    mh.endstate;
end

if mh.checkstate('T1_Reach')
    mh.Screen('FillOval', mh, mh.trialtarg('T1','getcolor'), mh.trialtarg('T1','getpos'));
    if mh.checkint('T1_Reach','T1_Reach') && ~mh.checkeye('T1')
        % waiting
    elseif ~mh.checkeye('T1')
        mh.stoptrial(0);
    else
        mh.stoptrial(1);
        mh.reward(mh.getint('reward'));
    end
    mh.endstate;
end
end
