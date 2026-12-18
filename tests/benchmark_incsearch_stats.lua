local M = {}

function M.summarize(samples)
  local valid = {}
  for _, sample in ipairs(samples) do
    if sample.ms and not sample.error then
      valid[#valid + 1] = sample.ms
    end
  end
  if #valid < 5 then
    return nil, #valid
  end
  table.sort(valid)
  return {
    count = #valid,
    min = valid[1],
    max = valid[#valid],
    median = (valid[math.floor((#valid + 1) / 2)] + valid[math.ceil((#valid + 1) / 2)]) / 2,
  }
end

function M.compare(before, after)
  if after.max < before.min then
    return "improved"
  elseif after.min > before.max then
    return "regressed"
  end
  return "inconclusive"
end

return M
