#!/usr/bin/env bash
# story-grammar.generated.sh (Kyklos hook lib) - how a story's text is read, written from StoryTextGrammar (change it, then write the file again).
# Sourced through lib/rulebook.sh only. Do not edit: the settings tests write this file again and fail on any difference.
# shellcheck disable=SC2034  # read by the scripts that source it
KYKLOS_RULE_BLOCKED_ON_USER_LABEL='status::blocked-on-user'
KYKLOS_RULE_BLOCKED_ON_BULLET='^[[:space:]]*[-*][[:space:]]+\*\*Blocked-On:\*\*'
KYKLOS_RULE_BLOCKED_SINCE='since ([0-9]{4}-[0-9]{2}-[0-9]{2}): '
KYKLOS_RULE_HEADING='^[ 	]*(#{1,6})[ 	]+(\S.*)$'
KYKLOS_RULE_TITLE_MARKUP='[*_`]|<[^>]*>'
KYKLOS_RULE_TITLE_TAIL='[ 	]*(\(|:| - | — | – ).*$'
KYKLOS_RULE_TASK_TITLE='^(tasks?|task list|tasklist|todo|to do|to-do|([a-z0-9]+ ){1,2}tasks|(remaining |open )?work)$'
KYKLOS_RULE_OPEN_TASK='^[ 	]*([-*+]|[0-9]+[.)])[ 	]+\[( |~)\]'
KYKLOS_RULE_ANY_TASK='^[ 	]*([-*+]|[0-9]+[.)])[ 	]+\[[ ~xX!]\]'
KYKLOS_RULE_WAITING_TASK='\(waits on [^()]*\)\s*$'
