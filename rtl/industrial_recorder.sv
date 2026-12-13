
`timescale 1ns/1ps

//============================================================
// MODULE: INDUSTRIAL PREDICTIVE DEBUG TRACE RECORDER
//============================================================

module industrial_recorder (

    // Clock and reset
    input logic clk,
    input logic rst,

    // Recorder activation control
    input logic active,

    // Torque monitoring inputs
    input logic [31:0] torque_in,
    input logic [31:0] torque_limit,

    // Monitoring and trace recording outputs
    output logic predictive_alert,
    output logic collision_alert,
    output logic freeze_done,
    output logic [3:0] mem_ptr

);

    //========================================================
    // CONFIGURABLE MONITORING PARAMETERS
    //========================================================

    // Minimum torque increase required to generate
    // a rapid torque-rise warning.
    parameter [31:0] SLOPE_THRESHOLD = 25;

    // Torque level at which a warning is generated.
    parameter [31:0] WARNING_THRESHOLD = 150;


    //========================================================
    // INTERNAL REGISTERS AND TRACE MEMORY
    //========================================================

    // Previous torque sample used for trend monitoring.
    // Kept unchanged for testbench hierarchical access.
    logic [31:0] prev_torque;

    // Indicates that collision detection has occurred.
    logic collision_triggered;

    // Counts the number of recorded post-collision samples.
    logic [3:0] post_collision_sample_count;

    // 16-entry on-chip circular trace buffer.
    // Kept unchanged for testbench hierarchical access.
    logic [31:0] trace_buffer [0:15];

    integer i;


    //========================================================
    // SEQUENTIAL MONITORING AND TRACE RECORDING LOGIC
    //========================================================

    always_ff @(posedge clk) begin

        //====================================================
        // 1. SYSTEM RESET
        //====================================================

        if (rst) begin

            predictive_alert <= 0;
            collision_alert  <= 0;
            freeze_done      <= 0;

            mem_ptr          <= 0;
            prev_torque      <= 35;

            collision_triggered <= 0;
            post_collision_sample_count <= 0;

            // Clear all 16 trace memory locations.
            for (i = 0; i < 16; i = i + 1)
                trace_buffer[i] <= 0;

        end

        //====================================================
        // 2. ACTIVE TORQUE MONITORING
        //====================================================

        else if (active && !freeze_done) begin

            //================================================
            // 3. COLLISION DETECTION
            //================================================

            if (!collision_triggered &&
                (torque_in > torque_limit)) begin

                collision_triggered <= 1;

                collision_alert <= 1;
                predictive_alert <= 0;

                // Update previous torque with collision value.
                prev_torque <= torque_in;

                // Collision-triggering sample is not stored.
                // Advance the trace buffer pointer.
                mem_ptr <= mem_ptr + 1'b1;

            end

            //================================================
            // 4. NORMAL TORQUE MONITORING AND RECORDING
            //================================================

            else if (!collision_triggered) begin

                // Generate predictive warning when:
                // A. Torque rises by more than SLOPE_THRESHOLD.
                // OR
                // B. Torque reaches WARNING_THRESHOLD.

                if (((torque_in > prev_torque) &&
                     ((torque_in - prev_torque) > SLOPE_THRESHOLD)) ||
                    (torque_in >= WARNING_THRESHOLD))

                    predictive_alert <= 1;

                else

                    predictive_alert <= 0;

                // Update previous torque sample.
                prev_torque <= torque_in;

                // Store normal operating torque sample.
                trace_buffer[mem_ptr] <= torque_in;

                // Advance circular buffer pointer.
                mem_ptr <= mem_ptr + 1'b1;

            end

            //================================================
            // 5. POST-COLLISION TRACE RECORDING
            //================================================

            else if (collision_triggered) begin

                // Disable predictive warning after collision.
                predictive_alert <= 0;

                // Update previous torque for every
                // post-collision sample.
                prev_torque <= torque_in;

                // Store post-collision torque sample.
                trace_buffer[mem_ptr] <= torque_in;

                // Advance circular buffer pointer.
                mem_ptr <= mem_ptr + 1'b1;

                // Increment post-collision sample counter.
                post_collision_sample_count <=
                    post_collision_sample_count + 1'b1;

                // Freeze trace recording after exactly
                // 11 post-collision samples.
                if (post_collision_sample_count == 10) begin

                    freeze_done <= 1;

                end

            end

        end

    end

endmodule
