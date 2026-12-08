# Samples

Throwaway parameters and tasks, for exercising the GUI tools without opening a
real animal's parameter file.

    parameters/SampleParameters.m   targets and intervals, covering the cases
                                    the Target Editor handles
    tasks/SampleTask.m              a two-target task that loads against them

Use them when you want to try Utils > Target Editor, including its Save, which
rewrites a target's `mh.addtarg` block in whichever file it is pointed at.
Point it here, not at a parameter file a session depends on.

Nothing in the lab runs these, so they are safe to edit or break. The automated
checks for the Target Editor read `parameters/SampleParameters.m`.
