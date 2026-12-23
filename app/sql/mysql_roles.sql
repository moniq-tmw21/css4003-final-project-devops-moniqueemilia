-- Execute as root after installing component_validate_password.
-- The deployment script injects generated, validated secrets outside Git.
SET GLOBAL validate_password.length = 15;
SET GLOBAL validate_password.policy = 'MEDIUM';
SET GLOBAL validate_password.special_char_count = 1;
-- admin receives campus DDL/DML only; app_rw DML only; app_ro SELECT only.
-- The schema is installed by the administrator before app startup.
