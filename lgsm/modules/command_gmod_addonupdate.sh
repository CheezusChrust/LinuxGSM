#!/bin/bash
# LinuxGSM command_gmod_addonupdate.sh module
# Description: Updates Garry's Mod addons installed via git by running git pull on each.

commandname="GMOD-ADDONUPDATE"
commandaction="Updating Git Addons"
moduleselfname="$(basename "$(readlink -f "${BASH_SOURCE[0]}")")"
fn_firstcommand_set

check.sh
core_logs.sh

# Seconds before a git pull is stopped, so a stuck pull can not keep the server offline.
addonupdatetimeout="30"
# Number of addons to update at the same time.
addonupdatejobs="6"

# Pulls one addon, saving the output and exit code for fn_gmod_addonupdate to report.
fn_gmod_addonupdate_pull() {
	GIT_TERMINAL_PROMPT=0 timeout -k 5 "${addonupdatetimeout}" git -C "${1}" pull --no-edit > "${2}.log" 2>&1 < /dev/null
	echo "$?" > "${2}.exitcode"
}

fn_gmod_addonupdate() {
	local addonsdir="${executabledir}/garrysmod/addons"

	if [ ! -d "${addonsdir}" ]; then
		fn_print_info_nl "No addons directory found: ${addonsdir}"
		fn_script_log_info "No addons directory found: ${addonsdir}"
		return
	fi

	fn_print_dots "Updating GMod addons"
	fn_script_log_info "Updating GMod git-based addons in ${addonsdir}"

	# Only addons directly inside the addons directory are loaded by the game.
	local git_dirs
	mapfile -t git_dirs < <(find "${addonsdir}" -mindepth 2 -maxdepth 2 -type d -name .git | sort)

	if [ "${#git_dirs[@]}" -eq 0 ]; then
		fn_print_info_nl "No git-based addons found in ${addonsdir}"
		fn_script_log_info "No git-based addons found in ${addonsdir}"
		return
	fi

	local results_dir
	if ! results_dir="$(mktemp -d)"; then
		fn_print_error_nl "Addon update skipped: unable to create a temporary directory"
		fn_script_log_error "Addon update skipped: unable to create a temporary directory"
		return
	fi

	local index
	local pids=()
	for index in "${!git_dirs[@]}"; do
		# Wait for the oldest pull when the maximum number are running.
		if [ "${index}" -ge "${addonupdatejobs}" ]; then
			wait "${pids[$((index - addonupdatejobs))]}"
		fi
		fn_gmod_addonupdate_pull "$(dirname "${git_dirs[${index}]}")" "${results_dir}/${index}" &
		pids+=("$!")
	done
	wait "${pids[@]}"

	local update_count=0
	local fail_count=0
	local addon_name git_output git_exitcode
	for index in "${!git_dirs[@]}"; do
		addon_name="$(basename "$(dirname "${git_dirs[${index}]}")")"
		git_output="$(cat "${results_dir}/${index}.log" 2> /dev/null)"
		git_exitcode="$(cat "${results_dir}/${index}.exitcode" 2> /dev/null)"
		if [ "${git_exitcode}" == "0" ]; then
			fn_print_ok_nl "Updating ${addon_name}"
			fn_script_log_pass "${addon_name} updated successfully"
			((update_count++))
		else
			# 124 and 137 are the exit codes when timeout stops the pull.
			if [ "${git_exitcode}" == "124" ] || [ "${git_exitcode}" == "137" ]; then
				git_output="Timed out after ${addonupdatetimeout} seconds${git_output:+: ${git_output}}"
			fi
			fn_print_fail_nl "Updating ${addon_name}"
			fn_script_log_error "${addon_name} failed to update"
			fn_script_log_error "${git_output}"
			echo -e "${git_output}"
			((fail_count++))
		fi
	done
	rm -rf "${results_dir:?}"

	fn_print_info_nl "Addon update complete: ${update_count} updated, ${fail_count} failed"
	fn_script_log_info "Addon update complete: ${update_count} updated, ${fail_count} failed"
}

fn_gmod_addonupdate
core_exit.sh
