package db

import (
	"database/sql"
	"fmt"
	"log"

	_ "github.com/jackc/pgx/v5/stdlib"

	"accounting-service/internal/config"
)

func Connect(cfg config.Config) (*sql.DB, error) {
	if cfg.DBPoolSize < 1 {
		return nil, fmt.Errorf("DB_POOL_SIZE must be a positive integer")
	}

	db, err := sql.Open("pgx", cfg.DSN())
	if err != nil {
		return nil, fmt.Errorf("open postgres connection: %w", err)
	}
	db.SetMaxOpenConns(cfg.DBPoolSize)
	db.SetMaxIdleConns(cfg.DBPoolSize)
	if err := db.Ping(); err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("ping postgres: %w", err)
	}
	log.Println("connected to postgres")
	return db, nil
}
