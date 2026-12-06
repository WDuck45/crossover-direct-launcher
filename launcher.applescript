property helperScript : "/Users/macos/crossover-direct.sh"

on run
	try
		set chosenFiles to choose file with prompt "Select Windows .exe file(s) to launch with CrossOver:" of type {"exe", "EXE", "com.microsoft.windows-executable"} multiple selections allowed true
		my handleItems(chosenFiles)
	on error errMsg number errNum
		if errNum is not -128 then
			display alert "CrossOver Direct Launcher Error" message errMsg as critical
		end if
	end try
end run

on open droppedItems
	my handleItems(droppedItems)
end open

on handleItems(itemList)
	repeat with anItem in itemList
		set itemPath to POSIX path of anItem
		my launchExe(itemPath)
	end repeat
end handleItems

on launchExe(exePath)
	try
		do shell script quoted form of helperScript & " --detach " & quoted form of exePath
	on error errMsg
		display alert "CrossOver Direct Launcher Failed" message ("Could not launch:" & linefeed & exePath & linefeed & linefeed & errMsg) as critical
	end try
end launchExe
