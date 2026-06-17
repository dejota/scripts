#

1. Open terminal with PowerShell

2. Open Powershell Profile

   ```
   notepad $PROFILE
   ```

   If you don't have one created

   ```
   New-Item -Path $PROFILE -Type File -Force
   ```

3. Select script, copy and paste in the file and save

   ### [Check for package updates](https://github.com/dejota/scripts/tree/main/windows/powershell/cpu)

4. Restart the data of your profile or close the terminal and open again

   ```
   . $PROFILE
   ```

5. Use the name of the function in the terminal
