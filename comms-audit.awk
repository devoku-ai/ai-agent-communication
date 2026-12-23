# comms-audit.awk
# Reads a tab separated message log between AI agents and flags the four
# problems that show up in agent to agent conversations.
#
# Columns: time, from, to, kind, thread, text
#   time    2026-12-21 08:30
#   kind    ask, answer or note
#
# Usage: awk -f comms-audit.awk [-v wait=30] [-v bounce=6]
#                               [-v roster=a,b,c] [-v strict=1] LOG.tsv
# Core awk only, no gawk extensions. Tested with gawk 5.4.

function days(y, m, d,    era, yoe, doy, doe) {
    if (m <= 2) y--
    era = int(y / 400)
    yoe = y - era * 400
    doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
    doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
    return era * 146097 + doe
}

function stamp(s) {
    if (s !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]$/) return -1
    return days(substr(s, 1, 4) + 0, substr(s, 6, 2) + 0, substr(s, 9, 2) + 0) * 1440 \
         + substr(s, 12, 2) * 60 + substr(s, 15, 2)
}

function problem(msg) {
    print "error: " FILENAME " line " FNR ": " msg > "/dev/stderr"
    bad = 1
}

function flag(i, name, detail) {
    nflags++
    f_time[nflags] = ts[i]; f_thread[nflags] = th[i]; f_name[nflags] = name
    f_from[nflags] = from[i]; f_to[nflags] = to[i]; f_detail[nflags] = detail
    count[name]++
}

BEGIN {
    FS = "\t"
    if (wait == "") wait = 30
    if (bounce == "") bounce = 6
    if (wait + 0 <= 0) { print "error: wait must be above 0" > "/dev/stderr"; fatal = 2; exit 2 }
    if (bounce + 0 < 2) { print "error: bounce must be 2 or more" > "/dev/stderr"; fatal = 2; exit 2 }
}

FNR == 1 && $1 == "time" { next }
NF < 6 { problem("expected 6 tab separated columns, got " NF); next }
{
    t = stamp($1)
    if (t < 0) { problem("time must look like 2026-12-21 08:30, got \"" $1 "\""); next }
    if ($4 != "ask" && $4 != "answer" && $4 != "note") {
        problem("kind must be ask, answer or note, got \"" $4 "\""); next
    }
    n++
    ts[n] = $1; from[n] = $2; to[n] = $3; kind[n] = $4; th[n] = $5; tm[n] = t
    speaks[$2] = 1
    if (t > last) last = t
    pairs[$2 " -> " $3]++
    seen[$5] = 1
}

END {
    if (fatal) exit fatal
    if (bad) exit 2
    if (n == 0) { print "error: no messages found" > "/dev/stderr"; exit 2 }

    if (roster != "") {
        k = split(roster, r, ",")
        for (i = 1; i <= k; i++) known[r[i]] = 1
    } else {
        for (a in speaks) known[a] = 1
    }

    for (i = 1; i <= n; i++) {
        unknown = !(to[i] in known)
        if (unknown) flag(i, "unknown recipient", to[i] " never appears in the roster")

        if (kind[i] == "ask") {
            asks++
            if (!unknown) {
                answered = 0
                for (j = i + 1; j <= n; j++) {
                    if (th[j] == th[i] && kind[j] == "answer" && from[j] == to[i] && to[j] == from[i]) {
                        answered = 1; break
                    }
                }
                if (answered) {
                    delay = tm[j] - tm[i]
                    if (delay > wait) flag(i, "late answer", delay " min to reply")
                } else if (last - tm[i] >= wait) {
                    flag(i, "unanswered", (last - tm[i]) " min with no reply")
                }
            }
        }

        p = prev[th[i]]
        if (p != "" && from[i] == to[p] && to[i] == from[p]) run[th[i]]++
        else run[th[i]] = 1
        if (run[th[i]] == bounce) flag(i, "possible loop", bounce " back and forth messages")
        prev[th[i]] = i
    }

    for (t in seen) nthreads++

    print "| Time | Thread | Flag | From | To | Detail |"
    print "|---|---|---|---|---|---|"
    for (i = 1; i <= nflags; i++)
        print "| " f_time[i] " | " f_thread[i] " | " f_name[i] " | " f_from[i] " | " f_to[i] " | " f_detail[i] " |"
    if (nflags == 0) print "| none | | | | | |"
    print ""

    np = 0
    for (pr in pairs) { np++; pname[np] = pr; pn[np] = pairs[pr] }
    for (i = 1; i <= np; i++) {
        best = i
        for (j = i + 1; j <= np; j++)
            if (pn[j] > pn[best] || (pn[j] == pn[best] && pname[j] < pname[best])) best = j
        tn = pname[i]; pname[i] = pname[best]; pname[best] = tn
        tc = pn[i]; pn[i] = pn[best]; pn[best] = tc
    }
    print "| Pair | Messages |"
    print "|---|---|"
    for (i = 1; i <= np; i++) print "| " pname[i] " | " pn[i] " |"
    print ""

    print "Messages read: " n
    print "Threads: " nthreads
    print "Questions asked: " asks + 0
    print "Unanswered: " count["unanswered"] + 0
    print "Late answers (over " wait " min): " count["late answer"] + 0
    print "Possible loops (" bounce " or more): " count["possible loop"] + 0
    print "Unknown recipients: " count["unknown recipient"] + 0

    if (strict == 1 && nflags > 0) exit 1
}
