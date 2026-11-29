-- Learning demo: cosine distance with tiny 3-number vectors.
CREATE TABLE public.vector_test (name text, v vector(3));

INSERT INTO public.vector_test VALUES
  ('RDS CPU high',              '[0.9, 0.1, 0.0]'),
  ('Database processor busy',   '[0.85, 0.15, 0.05]'),
  ('Replica lag increasing',    '[0.2, 0.9, 0.1]'),
  ('Pizza recipe',              '[0.0, 0.1, 0.95]');

-- Pretend this is the vector of the question "CPU is high"
SELECT name,
       round((v <=> '[0.88, 0.12, 0.02]')::numeric, 4) AS distance
FROM public.vector_test
ORDER BY v <=> '[0.88, 0.12, 0.02]';

DROP TABLE public.vector_test;
