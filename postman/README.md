# ApexDesk Postman Collection

This directory contains the Postman Collection and Environment for testing the ApexDesk Office Management API.

## Setup Instructions

1. **Import the Collection:** Open Postman, click `Import`, and select `ApexDesk_Postman_Collection.json`.
2. **Import the Environment:** Click `Import` again and select `ApexDesk_Local_Environment.json`.
3. **Select Environment:** In the top right corner of Postman, select the `ApexDesk Local` environment.
4. **Configure Credentials:** Edit the environment variables (like `admin_email`, `admin_password`) with the actual values. **Do NOT save production secrets or actual passwords in the JSON files directly.** Use Postman's current value field.
5. **Start FastAPI:** Ensure your backend is running locally on port 8000 (`uvicorn main:app --reload`).

## Authentication Automation

The Postman collection is configured with automated test scripts that run after login and OTP verification. 
1. Call `Admin Login`.
2. Check the console or email for the generated OTP.
3. Call `Admin Verify OTP` with the OTP. The script automatically extracts the JWT and stores it in the `admin_token` environment variable.
4. Subsequent Admin requests are pre-configured to use `Bearer {{admin_token}}`.
The same process applies to Employee login and the `employee_token`.

## Testing

You can use the built-in Collection Runner in Postman to test end-to-end flows, such as Employee Punch In followed by Punch Out.
