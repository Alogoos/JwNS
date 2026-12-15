#!/bin/bash

clear

if [[ $EUID -ne 0 ]]; then
	echo "Run w| sudo"
	exit 1
fi

echo "   __              __ __	"
echo "   \ \__      __/\ \ \ _\	"
echo "    \ \ \ /\ / /  \/ \ \	"
echo " /\_/ /\ V  V / /\  /_\ \	"
echo " \___/  \_/\_/\_\ \/ \__/	"
echo -en '\n'

mkdir -p /tmp/bind_data
touch /tmp/bind_data/{blocked_entries,query,rpz,status,refresh,totq,totr}

systemctl is-active named --quiet && { ss -lunt | grep ":53" && named-checkconf; } 1>/dev/null 2>&1
if [[ $? -ne 0 ]]; then
	echo "DNS is down"
	exit 1
fi

if [[ ! -s /var/cache/bind/bind_logs/tot_logs/aquery.log ]]; then
	echo "0" > /var/cache/bind/bind_logs/tot_logs/aquery.log
fi

if [[ ! -s /var/cache/bind/bind_logs/tot_logs/arpz.log ]]; then
        echo "0" > /var/cache/bind/bind_logs/tot_logs/arpz.log
fi

printf '\033[?25l'
LDATE=$(date +%d-%m-%Y)

grep -v "^;" /var/cache/bind/blocked/*.txt | wc -l > /tmp/bind_data/blocked_entries

function screen(){
	QUERIES=$(< /tmp/bind_data/query)
	RPZ=$(< /tmp/bind_data/rpz)
	CRPZ=$RPZ

        TOTQUERIES=$(< /tmp/bind_data/totq)
        TOTRPZ=$(< /tmp/bind_data/totr)

	STATUS=$(< /tmp/bind_data/status)
	REFRESH=$(< /tmp/bind_data/refresh)

	RPZ_DOM_ENTRIES=$(< /tmp/bind_data/blocked_entries)

	if [[ $TOTRPZ -gt 0 ]]; then
                TOT_BLOCK_RATE=$(($TOTRPZ*100 / $TOTQUERIES))
	fi

	if [[ $(head -n 5 /var/cache/bind/bind_logs/rpz.log | wc -l) -gt 4 ]]; then
                TRPZ=$(tac /var/cache/bind/bind_logs/rpz.log | awk '!line[$1 SUBSEP substr($2, 1, length($2)-4) SUBSEP $NF]++ {print $1, $2, $NF}' | head -n 5 | tac )
		if [[ $(echo "$TRPZ" | wc -l) -eq 5 ]]; then
                        true
                else
                        TRPZ=$(tail -n 5 /var/cache/bind/bind_logs/rpz.log | awk '{print $1, $2, $NF}')
                fi
		CRPZ=5
	else
		TRPZ=" Waiting for more Blocked Quaries ..."
		CRPZ=1
	fi


	if [[ $QUERIES -gt 0 ]]; then
		BLOCK_RATE=$(($RPZ*100 / $QUERIES))
	else
		BLOCK_RATE="-"
	fi

    printf "\r Status: %s\033[K\n\n" "$STATUS"
    printf " (Tot. Queries), Queries: (%s), %s\033[K\n" "$TOTQUERIES" "$QUERIES"
    printf " (Tot. Blocked Queries), Blocked Queries: (%s),  %s\033[K\n" "$TOTRPZ" "$RPZ"
    printf " (Tot. Block Rate), Block Rate: (%s%%), %s%%\033[K\n" "$TOT_BLOCK_RATE" "$BLOCK_RATE"
    printf " Block List Doms: %d\033[K\n\n" "$RPZ_DOM_ENTRIES"
    printf " Last Refresh: %s\033[K\n\n" "$REFRESH"
    printf "%s \033[K \n" "$TRPZ"
    printf " [r]efresh, [e]xit \033[K"
    printf "\033[%dA" "$((CRPZ+9))"
}

(
while true; do
	sleep 10
	WDATE=$(date +%d-%m-%Y)

	if [[ $WDATE != $LDATE ]]; then
		LDATE=$WDATE
		echo "$(( $(cat /var/cache/bind/bind_logs/query.log* | wc -l) + $(cat /var/cache/bind/bind_logs/tot_logs/aquery.log) ))" > /var/cache/bind/bind_logs/tot_logs/aquery.log
                echo "$(( $(cat /var/cache/bind/bind_logs/rpz.log* | wc -l) + $(cat /var/cache/bind/bind_logs/tot_logs/arpz.log) ))" > /var/cache/bind/bind_logs/tot_logs/arpz.log

		truncate -s 0 /var/cache/bind/bind_logs/{query.log*,rpz.log*}
	fi

	cat /var/cache/bind/bind_logs/query.log* | wc -l > /tmp/bind_data/query
	cat /var/cache/bind/bind_logs/rpz.log* | wc -l > /tmp/bind_data/rpz

	echo "$(( $(cat /tmp/bind_data/query) + $(cat /var/cache/bind/bind_logs/tot_logs/aquery.log) ))" > /tmp/bind_data/totq
        echo "$(( $(cat /tmp/bind_data/rpz) + $(cat /var/cache/bind/bind_logs/tot_logs/arpz.log) ))" > /tmp/bind_data/totr

	systemctl is-active named --quiet && { ss -lunt | grep ":53" && named-checkconf; } 1>/dev/null 2>&1
	if [[ $? -eq 0 ]]; then
		echo "ONLINE" > /tmp/bind_data/status
	else
		echo "OFFLINE" > /tmp/bind_data/status
	fi

	date +%H:%M:%S > /tmp/bind_data/refresh

	screen

	sleep 2

done
)&
APID=$!
echo " PID1: $$,  PID2: $APID"

function cleanup(){
        echo "$(( $(cat /var/cache/bind/bind_logs/query.log* | wc -l) + $(cat /var/cache/bind/bind_logs/tot_logs/aquery.log) ))" > /var/cache/bind/bind_logs/tot_logs/aquery.log
	echo "$(( $(cat /var/cache/bind/bind_logs/rpz.log* | wc -l) + $(cat /var/cache/bind/bind_logs/tot_logs/arpz.log) ))" > /var/cache/bind/bind_logs/tot_logs/arpz.log
	truncate -s 0 /var/cache/bind/bind_logs/{query.log*,rpz.log*}
	kill $APID 1>/dev/null 2>&1
	wait $APID 1>/dev/null 2>&1
	printf "\r \033[16B"
	printf "\033[?25h"
	clear
	echo "[+] Exited Succesfully"
}

trap cleanup EXIT
trap 'exit 0' SIGINT SIGTERM

sleep 10
while true; do
	if read -t 5 -n 1 -s key < /dev/tty ; then
                case "${key}" in
                        r)
        			cat /var/cache/bind/bind_logs/query.log* | wc -l > /tmp/bind_data/query
        			cat /var/cache/bind/bind_logs/rpz.log* | wc -l > /tmp/bind_data/rpz

        			echo "$(( $(cat /tmp/bind_data/query) + $(cat /var/cache/bind/bind_logs/tot_logs/aquery.log) ))" > /tmp/bind_data/totq
        			echo "$(( $(cat /tmp/bind_data/rpz) + $(cat /var/cache/bind/bind_logs/tot_logs/arpz.log) ))" > /tmp/bind_data/totr

        			systemctl is-active named --quiet && { ss -lunt | grep ":53" && named-checkconf; } 1>/dev/null 2>&1
       				if [[ $? -eq 0 ]]; then
               				 echo "ONLINE" > /tmp/bind_data/status
       				else
                			echo "OFFLINE" > /tmp/bind_data/status
        			fi

        			date +%H:%M:%S > /tmp/bind_data/refresh

        			screen
                                ;;
                        e)
                          	clear
                                exit 0
                                ;;
                esac
        fi
done

