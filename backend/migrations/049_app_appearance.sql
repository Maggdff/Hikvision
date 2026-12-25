CREATE TABLE app_appearance (
  section text PRIMARY KEY CHECK (section IN ('launch','navigation')),
  config jsonb NOT NULL CHECK (jsonb_typeof(config)='object')
);
