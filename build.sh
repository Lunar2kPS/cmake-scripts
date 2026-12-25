#!/bin/bash

# This is a helper script to build when Visual Studio is not available
#       (For example, when developing on MacOS or Linux systems).
# The default configuration is the 64-bit Release version for your OS.
# Note that you may pass a different config as an argument.
# To see the available values, see the "name" values of the configurationPresets array in CMakePresets.json

# COMMAND LINE USAGE:
# ./build.sh --config [CONFIG] --profile [PROFILE_NAME]
#   CONFIG must be Debug, Release, or RelWithDebInfo.
#   Based on your platform, it will automatically figure out the CMake preset name to use (such as "windows-x64-release" from --config Release if you're on Windows, for example)

# EXAMPLES:
#       ./cmake-scripts/build.sh --config Release         -> windows-x64-release
#       ./cmake-scripts/build.sh --config RelWithDebInfo  -> windows-x64-relwithdebinfo
#       ./cmake-scripts/build.sh --config Debug           -> linux-x64-debug

argCount=$#
args=("$@")

thisScriptFolder="$(dirname "${BASH_SOURCE[0]}")"
source "$thisScriptFolder/get-main-cmake.sh" # NOTE: This includes a call to get-platform.sh --silent.
source "$thisScriptFolder/path-utility.sh"
source "$thisScriptFolder/run-in-vs-cmd.sh"

# NOTE: These are default arg values:
config="Debug"
buildProfile=""

i=0
while (( i < argCount )); do
    currentArg="${args[$i]}"

    case "$currentArg" in
        "--config")
            if (( i + 1 >= argCount )); then
                printf "Missing value for --config.\n" >&2
                exit 1
            fi
            i=$((i + 1))
            config="${args[$i]}"
        ;;
        "--profile")
            if (( i + 1 >= argCount )); then
                printf "Missing value for --profile.\n" >&2
                exit 1
            fi
            i=$((i + 1))
            buildProfile="${args[$i]}"
        ;;
        "Debug"|"Release"|"RelWithDebInfo")
            printf "Bare config arguments are no longer supported. Use --config %s instead.\n" "$currentArg" >&2
            exit 1
        ;;
    esac

    i=$((i + 1))
done

lowercaseOSName="$(echo "$simpleOSName" | tr '[:upper:]' '[:lower:]')"
systemBitness="x64"
lowercaseConfig="$(echo "$config" | tr '[:upper:]' '[:lower:]')"
enginePresetName="$lowercaseOSName-$systemBitness-$lowercaseConfig" # NOTE: To match up with a CMake preset in CMakePresets.json

if [ "$foundCMakeLists" = true ]; then
    cd "$cmakeFolder"
fi

currentDir="$(pwd)"
prebuildScript="$(getAbsolutePath "$currentDir/scripts/pre-build.sh")"
postbuildScript="$(getAbsolutePath "$currentDir/scripts/post-build.sh")"

stdoutConnectedToATerminal=false
if [ -t 1 ]; then
    stdoutConnectedToATerminal=true
fi

if [ $stdoutConnectedToATerminal = true ]; then
    RED="\e[31m"
    GREEN="\e[32m"
    YELLOW="\e[33m"
    BLUE="\e[34m"
    MAGENTA="\e[35m"
    CYAN="\e[36m"
    RESET_COLOR="\e[0m"
else
    RED=""
    GREEN=""
    YELLOW=""
    BLUE=""
    MAGENTA=""
    CYAN=""
    RESET_COLOR=""
fi

if [ -f "$prebuildScript" ]; then
    printf "\n${BLUE}Pre-build script running...\n   ($prebuildScript)${RESET_COLOR}\n"
    
    # NOTE: We do NOT source here, because the pre-build/post-build scripts might have conflicting, unrelated variables set, such as $config.
    "$prebuildScript" --output-path "out/build/$enginePresetName" --config "$config" --args "$@"
    exitCode=$?
    if [ $exitCode -ne 0 ]; then
        printf "${RED}Pre-build script exited with error code $exitCode.${RESET_COLOR}\n"
        exit $exitCode
    fi
    printf "\n"
fi

hasCMakePresets=false
if [ -f "CMakePresets.json" ]; then
    printf "${BLUE}Building $enginePresetName...${RESET_COLOR}\n"
    printf "${BLUE}Generating project from CMake...${RESET_COLOR}\n"

    # NOTE: This means we HAVE To keep the build directory specified by the CMake preset, despite us wanting to have build profiles for some projects (like "editor", "game", etc.):
    #   I'd prefer to NOT over-complicate the CMakePresets.json file with even more presets (think: Win, Mac, Linux, etc. variants for EACH!)
    #   Instead, additional build scripts must copy THESE builds into their own folders as apart of their post-process build steps.
    hasCMakePresets=true
    runInVSCmdIfWindows "cmake --preset $enginePresetName"
else
    printf "${BLUE}Building $config...${RESET_COLOR}\n"
    printf "${BLUE}Generating project from CMake...${RESET_COLOR}\n"

    cmake  . -B "out/build" \
        -D CMAKE_BUILD_TYPE="$config"
fi

exitCode=$?
if [ $exitCode -ne 0 ]; then
    exit $exitCode
fi
printf "\n${BLUE}Running CMake build system...${RESET_COLOR}\n"
if [[ $hasCMakePresets == true ]]; then
    runInVSCmdIfWindows "cmake --build out/build/$enginePresetName"
else
    cmake --build "out/build" --config "$config"
fi

exitCode=$?
if [ $exitCode -ne 0 ]; then
    exit $exitCode
fi
if [ -f "$postbuildScript" ]; then
    printf "\n${BLUE}Post-build script running...\n    ($postbuildScript)${RESET_COLOR}\n"

    # NOTE: We do NOT source here, because the pre-build/post-build scripts might have conflicting, unrelated variables set, such as $config.
    "$postbuildScript" --exit-code $exitCode --output-path "out/build/$enginePresetName" --config "$config" --args "$@"

    # EXAMPLE POST-BUILD SCRIPT ARGS HANDLING:
    # #!/bin/bash

    # argCount=$#
    # args=("$@")

    # buildExitCode=0
    # outputPath=""
    # config=""

    # for ((i = 0; i < argCount; i = i + 2)); do
    #     currentArg="${args[$i]}"
    #     nextArg="${args[(($i + 1))]}"

    #     case "$currentArg" in
    #         "--exit-code")      buildExitCode="$nextArg";;
    #         "--output-path")    outputPath="$nextArg";;
    #         "--config")         config="$nextArg";;
    #     esac
    # done

    exitCode=$?
    if [ $exitCode -ne 0 ]; then
        printf "${RED}Post-build script exited with error code $exitCode.${RESET_COLOR}\n"
    fi
    printf "\n"
fi

"$thisScriptFolder/autoregenerate-vscode-launch.sh"

printf "\n${GREEN}SUCCESS!${RESET_COLOR}\n\n"
