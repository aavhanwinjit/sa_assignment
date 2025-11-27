DROP FUNCTION IF EXISTS get_employees_by_department(TEXT);
DROP VIEW IF EXISTS v_department_employee_counts;
DROP TABLE IF EXISTS employees CASCADE;
DROP TABLE IF EXISTS salary_level CASCADE;
DROP TABLE IF EXISTS department CASCADE;
DROP TABLE IF EXISTS cost_centre CASCADE;



CREATE TABLE cost_centre (
    cost_centre_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(50) NOT NULL,
    account_no VARCHAR(50)
);

CREATE TABLE department (
    department_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(50) NOT NULL,
    cost_centre_id INT REFERENCES cost_centre(cost_centre_id)
);

CREATE TABLE salary_level (
    salary_level_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    amount NUMERIC(7,2) NOT NULL,      
    increase_percentage SMALLINT
);

CREATE TABLE employees (
    employee_no INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    last_name VARCHAR(50) NOT NULL,
    first_name VARCHAR(50) NOT NULL,
    gender CHAR(1) NOT NULL,             
    id_number VARCHAR(20) NOT NULL,
    salary_level_id INT REFERENCES salary_level(salary_level_id),
    department_id INT REFERENCES department(department_id)
);



INSERT INTO cost_centre (name, account_no) VALUES
  ('CostCentre A', 'AC-101'),
  ('CostCentre B', 'AC-102');

INSERT INTO department (name, cost_centre_id) VALUES
  ('Sales', 1),
  ('Finance', 2),
  ('HR', 1),
  ('IT', 2);

INSERT INTO salary_level (amount, increase_percentage) VALUES
  (30000.00, 5),
  (50000.00, 7),
  (80000.00, 8);

INSERT INTO employees (last_name, first_name, gender, id_number, salary_level_id, department_id) VALUES
  ('Sharma','Aman','M','ID001', 1, 1),
  ('Gupta','Priya','F','ID002', 2, 2),
  ('Khan','Imran','M','ID003', 2, 1),
  ('Rao','Meera','F','ID004', 3, 3),
  ('Doe','John','M','ID005', NULL, NULL);



-- alter employee table last_name
ALTER TABLE employees
  ALTER COLUMN last_name TYPE VARCHAR(60);



-- c: function to get list of employees
CREATE OR REPLACE FUNCTION get_employees_by_department(dept_name TEXT DEFAULT NULL)
RETURNS TABLE (
    employee_no INT,
    first_name TEXT,
    last_name TEXT,
    gender CHAR(1),
    id_number TEXT,
    salary_level_id INT,
    department_id INT,
    department_name TEXT,
    cost_centre_id INT,
    cost_centre_name TEXT
)
AS $$
    SELECT e.employee_no,
           e.first_name,
           e.last_name,
           e.gender,
           e.id_number,
           e.salary_level_id,
           e.department_id,
           d.name AS department_name,
           d.cost_centre_id,
           cc.name AS cost_centre_name
    FROM employees e
    LEFT JOIN department d ON e.department_id = d.department_id
    LEFT JOIN cost_centre cc ON d.cost_centre_id = cc.cost_centre_id
    WHERE (dept_name IS NULL OR trim(dept_name) = '' OR d.name = dept_name)
    ORDER BY d.name NULLS FIRST, e.last_name, e.first_name;
$$ LANGUAGE sql;


SELECT * FROM get_employees_by_department(NULL);
SELECT * FROM get_employees_by_department('Sales');



-- d: return all departments with employee count
CREATE OR REPLACE VIEW v_department_employee_counts AS
SELECT
  d.department_id,
  d.name AS department_name,
  cc.name AS cost_centre_name,
  COUNT(e.employee_no) AS employee_count
FROM department d
LEFT JOIN employees e ON e.department_id = d.department_id
LEFT JOIN cost_centre cc ON d.cost_centre_id = cc.cost_centre_id
GROUP BY d.department_id, d.name, cc.name
ORDER BY d.name;


SELECT * FROM v_department_employee_counts;


-- e: get department wise gender count
CREATE OR REPLACE FUNCTION get_gender_counts_by_department(dept_name TEXT DEFAULT NULL)
RETURNS TABLE (
    department_name TEXT,
    male_count BIGINT,
    female_count BIGINT,
    other_or_null_count BIGINT
)
AS $$
    SELECT d.name AS department_name,
           SUM(CASE WHEN e.gender = 'M' THEN 1 ELSE 0 END) AS male_count,
           SUM(CASE WHEN e.gender = 'F' THEN 1 ELSE 0 END) AS female_count,
           SUM(CASE WHEN e.gender NOT IN ('M','F') OR e.gender IS NULL THEN 1 ELSE 0 END) AS other_or_null_count
    FROM department d
    LEFT JOIN employees e ON e.department_id = d.department_id
    WHERE (dept_name IS NULL OR trim(dept_name) = '' OR d.name = dept_name)
    GROUP BY d.name;
$$ LANGUAGE sql;


SELECT * FROM get_gender_counts_by_department('Sales')
SELECT * FROM get_gender_counts_by_department(NULL);


-- f: return employee salary and department from employeeNo
CREATE OR REPLACE FUNCTION get_employee_salary_and_department(emp_no INT)
RETURNS TABLE (
    employee_no INT,
    first_name TEXT,
    last_name TEXT,
    salary_amount NUMERIC,
    department_name TEXT,
    cost_centre_name TEXT
)
AS $$
    SELECT e.employee_no,
           e.first_name,
           e.last_name,
           sl.amount AS salary_amount,
           d.name AS department_name,
           cc.name AS cost_centre_name
    FROM employees e
    LEFT JOIN salary_level sl ON e.salary_level_id = sl.salary_level_id
    LEFT JOIN department d ON e.department_id = d.department_id
    LEFT JOIN cost_centre cc ON d.cost_centre_id = cc.cost_centre_id
    WHERE e.employee_no = emp_no;
$$ LANGUAGE sql;


SELECT * FROM get_employee_salary_and_department(1);



-- g: 
CREATE OR REPLACE VIEW v_employees_orphan_salary_levels AS
SELECT e.employee_no, e.first_name, e.last_name, e.salary_level_id
FROM employees e
LEFT JOIN salary_level s ON e.salary_level_id = s.salary_level_id
WHERE s.salary_level_id IS NULL
  AND e.salary_level_id IS NOT NULL;


SELECT * FROM v_employees_orphan_salary_levels;