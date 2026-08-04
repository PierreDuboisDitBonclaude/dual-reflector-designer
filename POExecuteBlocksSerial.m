function outputs = POExecuteBlocksSerial(block_function, plan)
%POEXECUTEBLOCKSSERIAL Execute consecutive PO blocks on the client CPU.

    outputs = cell(plan.block_count, 1);
    for block_index = 1:plan.block_count
        outputs{block_index} = block_function(plan.ranges(block_index, :));
    end
end
