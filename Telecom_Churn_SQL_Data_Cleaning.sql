/*
PROJECT: Telecom Customer Churn
PURPOSE: SQL DATA VALIDATION + DATA CLEANING 
DATABASE: Telecom_Churn
SOURCE TABLE: dbo.TelecomCustomers_Raw

*/

USE Telecom_Churn;
GO

SET NOCOUNT ON;
GO

-- SAFETY CHECKS
-- ==============================================================

IF OBJECT_ID(N'dbo.TelecomCustomers_Raw', N'U') IS NULL
BEGIN
    THROW 50001, 'Source table dbo.TelecomCustomers_Raw was not found in Telecom_Churn.', 1;
END;
GO

PRINT 'Phase 0 passed: source table exists.';
GO


-- PHASE 1 - SOURCE DATA PROFILE
-- ==============================================================

SELECT
    COUNT_BIG(*) AS Total_Rows,
    COUNT(DISTINCT CustomerID) AS Distinct_CustomerIDs
FROM dbo.TelecomCustomers_Raw;
GO

-- Duplicate CustomerIDs 

SELECT
    CustomerID,
    COUNT(*) AS Duplicate_Count
FROM dbo.TelecomCustomers_Raw
GROUP BY CustomerID
HAVING COUNT(*) > 1;


-- NULL counts for every source column.

SELECT 'CustomerID' AS Column_Name, COUNT_BIG(*) AS Null_Count
FROM dbo.TelecomCustomers_Raw WHERE CustomerID IS NULL
UNION ALL
SELECT 'Gender', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE Gender IS NULL
UNION ALL
SELECT 'SeniorCitizen', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE SeniorCitizen IS NULL
UNION ALL
SELECT 'Partner', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE Partner IS NULL
UNION ALL
SELECT 'Dependents', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE Dependents IS NULL
UNION ALL
SELECT 'Tenure_Months', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE Tenure_Months IS NULL
UNION ALL
SELECT 'PhoneService', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE PhoneService IS NULL
UNION ALL
SELECT 'MultipleLines', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE MultipleLines IS NULL
UNION ALL
SELECT 'InternetService', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE InternetService IS NULL
UNION ALL
SELECT 'Contract', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE Contract IS NULL
UNION ALL
SELECT 'PaperlessBilling', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE PaperlessBilling IS NULL
UNION ALL
SELECT 'PaymentMethod', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE PaymentMethod IS NULL
UNION ALL
SELECT 'MonthlyCharges', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE MonthlyCharges IS NULL
UNION ALL
SELECT 'TotalCharges', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE TotalCharges IS NULL
UNION ALL
SELECT 'Churn', COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw WHERE Churn IS NULL;


-- Blank/whitespace-only text values.

SELECT
    SUM(CASE WHEN CustomerID IS NOT NULL AND LTRIM(RTRIM(CustomerID)) = '' THEN 1 ELSE 0 END) AS Blank_CustomerID,
    SUM(CASE WHEN Gender IS NOT NULL AND LTRIM(RTRIM(Gender)) = '' THEN 1 ELSE 0 END) AS Blank_Gender,
    SUM(CASE WHEN InternetService IS NOT NULL AND LTRIM(RTRIM(InternetService)) = '' THEN 1 ELSE 0 END) AS Blank_InternetService,
    SUM(CASE WHEN Contract IS NOT NULL AND LTRIM(RTRIM(Contract)) = '' THEN 1 ELSE 0 END) AS Blank_Contract,
    SUM(CASE WHEN PaymentMethod IS NOT NULL AND LTRIM(RTRIM(PaymentMethod)) = '' THEN 1 ELSE 0 END) AS Blank_PaymentMethod
FROM dbo.TelecomCustomers_Raw;


-- Check expected categories in text columns

SELECT 'Gender' AS Column_Name, CAST(Gender AS NVARCHAR(100)) AS Unexpected_Value, COUNT_BIG(*) AS Records
FROM dbo.TelecomCustomers_Raw
WHERE Gender IS NOT NULL
  AND UPPER(LTRIM(RTRIM(Gender))) NOT IN ('MALE', 'FEMALE')
GROUP BY Gender
UNION ALL
SELECT 'InternetService', CAST(InternetService AS NVARCHAR(100)), COUNT_BIG(*)
FROM dbo.TelecomCustomers_Raw
WHERE InternetService IS NOT NULL
  AND UPPER(LTRIM(RTRIM(InternetService))) NOT IN ('DSL', 'FIBER OPTIC', 'NO')
GROUP BY InternetService
UNION ALL
SELECT 'Contract', CAST(Contract AS NVARCHAR(100)), COUNT_BIG(*)
FROM dbo.TelecomCustomers_Raw
WHERE Contract IS NOT NULL
  AND UPPER(LTRIM(RTRIM(Contract))) NOT IN ('MONTH-TO-MONTH', 'ONE YEAR', 'TWO YEAR')
GROUP BY Contract
UNION ALL
SELECT 'PaymentMethod', CAST(PaymentMethod AS NVARCHAR(100)), COUNT_BIG(*)
FROM dbo.TelecomCustomers_Raw
WHERE PaymentMethod IS NOT NULL
  AND UPPER(LTRIM(RTRIM(PaymentMethod))) NOT IN
      ('ELECTRONIC CHECK', 'MAILED CHECK', 'BANK TRANSFER (AUTOMATIC)', 'CREDIT CARD (AUTOMATIC)')
GROUP BY PaymentMethod;


-- Numeric validity checks.

SELECT
    SUM(CASE WHEN MonthlyCharges < 0 THEN 1 ELSE 0 END) AS Negative_MonthlyCharges,
    SUM(CASE WHEN TotalCharges < 0 THEN 1 ELSE 0 END) AS Negative_TotalCharges,
    SUM(CASE WHEN MonthlyCharges IS NULL THEN 1 ELSE 0 END) AS Null_MonthlyCharges,
    SUM(CASE WHEN TotalCharges IS NULL THEN 1 ELSE 0 END) AS Null_TotalCharges
FROM dbo.TelecomCustomers_Raw;


-- Logical consistency review. Do not auto-correct these records:
-- review rows where MultipleLines says Yes (1) but PhoneService says No (0)

SELECT *
FROM dbo.TelecomCustomers_Raw
WHERE PhoneService = 0
  AND MultipleLines = 1;


-- PHASE 2 - STANDARDIZE INTO A STAGING TABLE
-- ==============================================================

IF OBJECT_ID('tempdb..#TelecomStage') IS NOT NULL
    DROP TABLE #TelecomStage;

SELECT
    ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS SourceRowNumber,
    CAST(NULLIF(LTRIM(RTRIM(CustomerID)), '') AS NVARCHAR(255)) AS CustomerID,

    CASE UPPER(LTRIM(RTRIM(Gender)))
        WHEN 'MALE' THEN 'Male'
        WHEN 'FEMALE' THEN 'Female'
        ELSE NULLIF(LTRIM(RTRIM(Gender)), '')
    END AS Gender,

    -- These source columns are already BIT: valid values are 0, 1, or NULL.
    -- Keep NULL unchanged so the quality checks can identify missing values.
    SeniorCitizen,
    Partner,
    Dependents,
    CONVERT(SMALLINT, Tenure_Months) AS Tenure_Months,
    PhoneService,
    MultipleLines,

    CASE UPPER(LTRIM(RTRIM(InternetService)))
        WHEN 'DSL' THEN 'DSL'
        WHEN 'FIBER OPTIC' THEN 'Fiber Optic'
        WHEN 'NO' THEN 'No'
        ELSE NULLIF(LTRIM(RTRIM(InternetService)), '')
    END AS InternetService,

    CASE UPPER(LTRIM(RTRIM(Contract)))
        WHEN 'MONTH-TO-MONTH' THEN 'Month-to-month'
        WHEN 'ONE YEAR' THEN 'One year'
        WHEN 'TWO YEAR' THEN 'Two year'
        ELSE NULLIF(LTRIM(RTRIM(Contract)), '')
    END AS Contract,

    PaperlessBilling,

    CASE UPPER(LTRIM(RTRIM(PaymentMethod)))
        WHEN 'ELECTRONIC CHECK' THEN 'Electronic Check'
        WHEN 'MAILED CHECK' THEN 'Mailed Check'
        WHEN 'BANK TRANSFER (AUTOMATIC)' THEN 'Bank Transfer (Automatic)'
        WHEN 'CREDIT CARD (AUTOMATIC)' THEN 'Credit Card (Automatic)'
        ELSE NULLIF(LTRIM(RTRIM(PaymentMethod)), '')
    END AS PaymentMethod,

    TRY_CONVERT(DECIMAL(10,2), MonthlyCharges) AS MonthlyCharges,
    TRY_CONVERT(DECIMAL(12,2), TotalCharges) AS TotalCharges,
    Churn
INTO #TelecomStage
FROM dbo.TelecomCustomers_Raw;
GO

SELECT COUNT_BIG(*) AS Staged_Rows
FROM #TelecomStage;


-- PHASE 3 - BUILD QUALITY ISSUES / REJECTED ROW LOG
-- ==============================================================

IF OBJECT_ID(N'dbo.TelecomCustomers_QualityIssues', N'U') IS NOT NULL
    DROP TABLE dbo.TelecomCustomers_QualityIssues;
GO

;WITH DuplicateIDs AS
(
    SELECT CustomerID
    FROM #TelecomStage
    WHERE CustomerID IS NOT NULL
    GROUP BY CustomerID
    HAVING COUNT_BIG(*) > 1
)
SELECT
    s.SourceRowNumber,
    s.CustomerID,
    CONCAT(
        CASE WHEN s.CustomerID IS NULL THEN 'Missing or blank CustomerID; ' ELSE '' END,
        CASE WHEN s.Gender IS NULL THEN 'Missing Gender; '
             WHEN UPPER(s.Gender) NOT IN ('MALE', 'FEMALE') THEN 'Unexpected Gender category; ' ELSE '' END,
        CASE WHEN s.SeniorCitizen IS NULL THEN 'Missing SeniorCitizen; ' ELSE '' END,
        CASE WHEN s.Partner IS NULL THEN 'Missing Partner; ' ELSE '' END,
        CASE WHEN s.Dependents IS NULL THEN 'Missing Dependents; ' ELSE '' END,
        CASE WHEN s.Tenure_Months IS NULL THEN 'Missing Tenure_Months; ' ELSE '' END,
        CASE WHEN s.PhoneService IS NULL THEN 'Missing PhoneService; ' ELSE '' END,
        CASE WHEN s.InternetService IS NULL THEN 'Missing InternetService; '
             WHEN UPPER(s.InternetService) NOT IN ('DSL', 'FIBER OPTIC', 'NO') THEN 'Unexpected InternetService category; ' ELSE '' END,
        CASE WHEN s.Contract IS NULL THEN 'Missing Contract; '
             WHEN UPPER(s.Contract) NOT IN ('MONTH-TO-MONTH', 'ONE YEAR', 'TWO YEAR') THEN 'Unexpected Contract category; ' ELSE '' END,
        CASE WHEN s.PaperlessBilling IS NULL THEN 'Missing PaperlessBilling; ' ELSE '' END,
        CASE WHEN s.PaymentMethod IS NULL THEN 'Missing PaymentMethod; '
             WHEN UPPER(s.PaymentMethod) NOT IN
                  ('ELECTRONIC CHECK', 'MAILED CHECK', 'BANK TRANSFER (AUTOMATIC)', 'CREDIT CARD (AUTOMATIC)')
                  THEN 'Unexpected PaymentMethod category; ' ELSE '' END,
        CASE WHEN s.MonthlyCharges IS NULL THEN 'Missing/unconvertible MonthlyCharges; '
             WHEN s.MonthlyCharges < 0 THEN 'Negative MonthlyCharges; ' ELSE '' END,
        CASE WHEN s.TotalCharges IS NULL THEN 'Missing/unconvertible TotalCharges; '
             WHEN s.TotalCharges < 0 THEN 'Negative TotalCharges; ' ELSE '' END,
        CASE WHEN s.Churn IS NULL THEN 'Missing Churn; ' ELSE '' END,
        CASE WHEN d.CustomerID IS NOT NULL THEN 'Duplicate CustomerID; ' ELSE '' END
    ) AS IssueDetails
INTO dbo.TelecomCustomers_QualityIssues
FROM #TelecomStage AS s
LEFT JOIN DuplicateIDs AS d
    ON d.CustomerID = s.CustomerID
WHERE
       s.CustomerID IS NULL
    OR s.Gender IS NULL OR UPPER(s.Gender) NOT IN ('MALE', 'FEMALE')
    OR s.SeniorCitizen IS NULL
    OR s.Partner IS NULL
    OR s.Dependents IS NULL
    OR s.Tenure_Months IS NULL
    OR s.PhoneService IS NULL
    OR s.InternetService IS NULL OR UPPER(s.InternetService) NOT IN ('DSL', 'FIBER OPTIC', 'NO')
    OR s.Contract IS NULL OR UPPER(s.Contract) NOT IN ('MONTH-TO-MONTH', 'ONE YEAR', 'TWO YEAR')
    OR s.PaperlessBilling IS NULL
    OR s.PaymentMethod IS NULL OR UPPER(s.PaymentMethod) NOT IN
       ('ELECTRONIC CHECK', 'MAILED CHECK', 'BANK TRANSFER (AUTOMATIC)', 'CREDIT CARD (AUTOMATIC)')
    OR s.MonthlyCharges IS NULL OR s.MonthlyCharges < 0
    OR s.TotalCharges IS NULL OR s.TotalCharges < 0
    OR s.Churn IS NULL
    OR d.CustomerID IS NOT NULL;


-- PHASE 4 - CREATE THE CLEAN ANALYTICAL TABLE
-- ==============================================================

IF OBJECT_ID(N'dbo.TelecomCustomers_Clean', N'U') IS NOT NULL
    DROP TABLE dbo.TelecomCustomers_Clean;
GO

;WITH DuplicateIDs AS
(
    SELECT CustomerID
    FROM #TelecomStage
    WHERE CustomerID IS NOT NULL
    GROUP BY CustomerID
    HAVING COUNT_BIG(*) > 1
)
SELECT
    s.CustomerID,
    s.Gender,
    s.SeniorCitizen,
    s.Partner,
    s.Dependents,
    s.Tenure_Months,
    s.PhoneService,
    s.MultipleLines,
    s.InternetService,
    s.Contract,
    s.PaperlessBilling,
    s.PaymentMethod,
    s.MonthlyCharges,
    s.TotalCharges,
    s.Churn
INTO dbo.TelecomCustomers_Clean
FROM #TelecomStage AS s
LEFT JOIN DuplicateIDs AS d
    ON d.CustomerID = s.CustomerID
WHERE
       s.CustomerID IS NOT NULL
    AND UPPER(s.Gender) IN ('MALE', 'FEMALE')
    AND s.SeniorCitizen IS NOT NULL
    AND s.Partner IS NOT NULL
    AND s.Dependents IS NOT NULL
    AND s.Tenure_Months IS NOT NULL
    AND s.PhoneService IS NOT NULL
    AND UPPER(s.InternetService) IN ('DSL', 'FIBER OPTIC', 'NO')
    AND UPPER(s.Contract) IN ('MONTH-TO-MONTH', 'ONE YEAR', 'TWO YEAR')
    AND s.PaperlessBilling IS NOT NULL
    AND s.PaymentMethod IN
        ('ELECTRONIC CHECK', 'MAILED CHECK', 'BANK TRANSFER (AUTOMATIC)', 'CREDIT CARD (AUTOMATIC)')
    AND s.MonthlyCharges IS NOT NULL AND s.MonthlyCharges >= 0
    AND s.TotalCharges IS NOT NULL AND s.TotalCharges >= 0
    AND s.Churn IS NOT NULL
    AND d.CustomerID IS NULL;


-- Add a primary key only after the duplicate check has been applied.

ALTER TABLE dbo.TelecomCustomers_Clean
ALTER COLUMN CustomerID NVARCHAR(50) NOT NULL;
GO

ALTER TABLE dbo.TelecomCustomers_Clean
ADD CONSTRAINT PK_TelecomCustomers_Clean PRIMARY KEY (CustomerID);
GO


-- PHASE 5 - FINAL CLEANING VALIDATION
-- ==============================================================

SELECT
    (SELECT COUNT_BIG(*) FROM dbo.TelecomCustomers_Raw) AS Raw_Rows,
    (SELECT COUNT_BIG(*) FROM dbo.TelecomCustomers_Clean) AS Clean_Rows,
    (SELECT COUNT_BIG(*) FROM dbo.TelecomCustomers_QualityIssues) AS Rows_With_Quality_Issues;
GO

-- Confirm clean table has no duplicate CustomerIDs.
SELECT CustomerID, COUNT(*) AS Duplicate_Count
FROM dbo.TelecomCustomers_Clean
GROUP BY CustomerID
HAVING COUNT(*) > 1;
GO

-- Confirm required fields are not NULL in the clean table.
SELECT
    SUM(CASE WHEN CustomerID IS NULL THEN 1 ELSE 0 END) AS Null_CustomerID,
    SUM(CASE WHEN Gender IS NULL THEN 1 ELSE 0 END) AS Null_Gender,
    SUM(CASE WHEN MonthlyCharges IS NULL THEN 1 ELSE 0 END) AS Null_MonthlyCharges,
    SUM(CASE WHEN TotalCharges IS NULL THEN 1 ELSE 0 END) AS Null_TotalCharges,
    SUM(CASE WHEN SeniorCitizen IS NULL THEN 1 ELSE 0 END) AS Null_SeniorCitizen,
    SUM(CASE WHEN Partner IS NULL THEN 1 ELSE 0 END) AS Null_Partner,
    SUM(CASE WHEN Dependents IS NULL THEN 1 ELSE 0 END) AS Null_Dependents,
    SUM(CASE WHEN PhoneService IS NULL THEN 1 ELSE 0 END) AS Null_PhoneService,
    SUM(CASE WHEN PaperlessBilling IS NULL THEN 1 ELSE 0 END) AS Null_PaperlessBilling,
    SUM(CASE WHEN Churn IS NULL THEN 1 ELSE 0 END) AS Null_Churn
FROM dbo.TelecomCustomers_Clean;


-- Inspect records that were held out of the clean table.

SELECT TOP (100) *
FROM dbo.TelecomCustomers_QualityIssues
ORDER BY SourceRowNumber;


-- Final clean dataset preview.

SELECT TOP (20) *
FROM dbo.TelecomCustomers_Clean
ORDER BY CustomerID;


PRINT 'SQL data validation and cleaning script completed.';
PRINT 'Use dbo.TelecomCustomers_Clean as the input dataset for Python analysis.';
GO
