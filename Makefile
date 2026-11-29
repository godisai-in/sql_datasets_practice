.PHONY: up down reset dvd itsm timescale-up timescale-down timescale-reset itsm-ts

up:
	docker compose up -d --wait

down:
	docker compose down

reset:
	docker compose down -v
	docker compose up -d --wait

dvd:
	docker compose exec db psql -U postgres -d dvdrental

itsm:
	docker compose exec db psql -U postgres -d itsm

timescale-up:
	docker compose --profile timescale up -d --wait timescale

timescale-down:
	docker compose --profile timescale rm -sf timescale

timescale-reset: timescale-down
	docker volume rm -f sql-in-depth-timescale-data
	$(MAKE) timescale-up

itsm-ts:
	docker compose exec timescale psql -U postgres -d itsm_ts
