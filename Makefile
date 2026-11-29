.PHONY: up down reset dvd itsm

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
