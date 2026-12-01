package config

import "testing"

func TestLoadDBPoolSize(t *testing.T) {
	tests := []struct {
		name     string
		value    string
		expected int
	}{
		{name: "default", value: "", expected: 10},
		{name: "environment override", value: "7", expected: 7},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			t.Setenv("DB_POOL_SIZE", test.value)
			if got := Load().DBPoolSize; got != test.expected {
				t.Fatalf("DBPoolSize = %d, want %d", got, test.expected)
			}
		})
	}
}
