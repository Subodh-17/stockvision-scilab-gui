// Driver: runs SV_SCRIPT under try/catch so any error exits non-zero instead of hanging at the prompt.
__s = getenv("SV_SCRIPT", "");
try
    exec(__s, -1);
catch
    mprintf("\nDRIVER: UNCAUGHT ERROR: %s\n", strcat(lasterror(), " "));
    exit(3);
end
exit(0);
