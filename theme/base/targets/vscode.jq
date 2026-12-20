def themeValid:
  (.base | type == "string" and length > 0) and
  (.colors | type == "object" and length > 0 and all(.[]; type == "string")) and
  (.tokenColors | type == "array" and length > 0 and all(.[]; .scope != null and (.settings | type == "object")));

def rulesMerge($rules):
  if . == null then $rules
  elif type != "array" then error("Expected textMateRules to be an array")
  else
    ($rules | map(.scope)) as $managed
    | $rules + map(.scope as $scope | select(all($managed[]; . != $scope)))
  end;

$theme[0].vscode as $vscode
| if ($theme | length) != 1 or ($vscode | themeValid | not) then
    error("Missing or invalid VSCodium theme metadata")
  elif length != 1 or (.[0] | type) != "object" then
    error("Expected one settings object")
  else .[0] end
| .["workbench.colorTheme"] = $vscode.base
| .["workbench.colorCustomizations"] += $vscode.colors
| .["editor.tokenColorCustomizations"].textMateRules |= rulesMerge($vscode.tokenColors)
| .["editor.semanticHighlighting.enabled"] = false
