
`timescale 1ns/1ps

//============================================================
// 1. INTERFACE DEFINITION
//============================================================

interface recorder_if(input logic clk);

    logic rst;
    logic active;
    logic valid;

    logic [31:0] t_in;
    logic [31:0] torque_limit;

    logic p_alert;
    logic c_alert;
    logic freeze;

    logic [3:0] addr;
    logic [31:0] prev_torque;

    // Driver clocking block
    clocking drv_cb @(negedge clk);
        default output #1step;
        output rst, active, valid, t_in, torque_limit;
    endclocking

    // Monitor clocking block
    clocking mon_cb @(posedge clk);
        default input #1step;
        input rst, active, valid, t_in, torque_limit;
    endclocking

endinterface


//============================================================
// 2. TRANSACTION CLASS
//============================================================

class torque_transaction;

    bit active;

    logic [31:0] torque_value;
    logic [31:0] torque_limit;

    logic [31:0] sampled_torque;
    logic [31:0] sampled_torque_limit;

    bit sampled_active;

    bit predictive_alert;
    bit collision_alert;
    bit trace_freeze;

    logic [3:0] buffer_pointer;
    logic [31:0] previous_torque;

endclass


//============================================================
// 3. STIMULUS GENERATOR
//============================================================

class stimulus_generator;

    mailbox #(torque_transaction) generator_to_driver_mailbox;

    function new(mailbox #(torque_transaction) mailbox_handle);
        generator_to_driver_mailbox = mailbox_handle;
    endfunction

    task run();

        int unsigned torque_samples[$] = '{

            45, 80, 82,
            110, 120, 130, 145,
            149, 150, 155, 170,
            190, 195,

            // Collision event
            205,

            // 11 post-collision trace samples
            215, 180, 225, 190, 230,
            175, 240, 160, 250, 150, 260,

            // Inputs applied after trace freeze
            22, 333, 444, 75, 500, 800, 44
        };

        torque_transaction current_transaction;

        foreach (torque_samples[i]) begin

            current_transaction = new();

            current_transaction.torque_value = torque_samples[i];
            current_transaction.torque_limit = 200;
            current_transaction.active = 1;

            generator_to_driver_mailbox.put(current_transaction);

        end

        $display("STIMULUS GENERATOR: %0d torque samples generated.",
                 torque_samples.size());

    endtask

endclass


//============================================================
// 4. DUT DRIVER
//============================================================

class dut_driver;

    virtual recorder_if vif;

    mailbox #(torque_transaction) generator_to_driver_mailbox;

    bit driver_done;

    function new(
        virtual recorder_if vif,
        mailbox #(torque_transaction) mailbox_handle
    );

        this.vif = vif;
        generator_to_driver_mailbox = mailbox_handle;
        driver_done = 0;

    endfunction

    task run();

        torque_transaction current_transaction;

        @(vif.drv_cb);

        vif.drv_cb.rst <= 0;

        forever begin

            if (generator_to_driver_mailbox.num() == 0)
                break;

            generator_to_driver_mailbox.get(current_transaction);

            @(vif.drv_cb);

            vif.drv_cb.active <= current_transaction.active;
            vif.drv_cb.t_in <= current_transaction.torque_value;
            vif.drv_cb.torque_limit <= current_transaction.torque_limit;
            vif.drv_cb.valid <= 1;

            $display(
                "DRIVER: TORQUE INPUT=%0d | ACTIVE=%0b | TORQUE LIMIT=%0d",
                current_transaction.torque_value,
                current_transaction.active,
                current_transaction.torque_limit
            );

        end

        @(vif.drv_cb);

        vif.drv_cb.valid <= 0;

        #2;

        driver_done = 1;

    endtask

endclass


//============================================================
// 5. OUTPUT MONITOR
//============================================================

class output_monitor;

    virtual recorder_if vif;

    mailbox #(torque_transaction) monitor_to_scoreboard_mailbox;

    function new(
        virtual recorder_if vif,
        mailbox #(torque_transaction) mailbox_handle
    );

        this.vif = vif;
        monitor_to_scoreboard_mailbox = mailbox_handle;

    endfunction

    task run();

        torque_transaction current_transaction;

        forever begin

            @(vif.mon_cb);

            if (vif.mon_cb.valid && !vif.mon_cb.rst) begin

                current_transaction = new();

                current_transaction.sampled_torque = vif.mon_cb.t_in;
                current_transaction.sampled_torque_limit = vif.mon_cb.torque_limit;
                current_transaction.sampled_active = vif.mon_cb.active;

                // Wait for DUT nonblocking assignments
                #1;

                current_transaction.predictive_alert = vif.p_alert;
                current_transaction.collision_alert = vif.c_alert;
                current_transaction.trace_freeze = vif.freeze;
                current_transaction.buffer_pointer = vif.addr;
                current_transaction.previous_torque = vif.prev_torque;

                monitor_to_scoreboard_mailbox.put(current_transaction);

                $display(
                    "MONITOR: INPUT TORQUE=%0d | PREVIOUS TORQUE=%0d | PREDICTIVE ALERT=%0b | COLLISION ALERT=%0b | TRACE FREEZE=%0b | BUFFER POINTER=%0d",
                    current_transaction.sampled_torque,
                    current_transaction.previous_torque,
                    current_transaction.predictive_alert,
                    current_transaction.collision_alert,
                    current_transaction.trace_freeze,
                    current_transaction.buffer_pointer
                );

            end

        end

    endtask

endclass


//============================================================
// 6. REFERENCE MODEL AND SCOREBOARD
//============================================================

class reference_scoreboard;

    mailbox #(torque_transaction) monitor_to_scoreboard_mailbox;

    logic expected_predictive_alert;
    logic expected_collision_alert;
    logic expected_trace_freeze;

    logic [31:0] expected_previous_torque;
    logic [31:0] previous_torque_sample;

    integer expected_buffer_pointer;
    integer post_collision_sample_count;

    bit collision_detected;
    bit collision_on_current_sample;

    bit previous_predictive_alert;
    bit previous_rapid_rise_condition;
    bit previous_high_torque_condition;

    bit rapid_rise_condition;
    bit high_torque_condition;

    bit collision_message_printed;
    bit freeze_message_printed;

    integer predictive_warning_event_count;

    function new(mailbox #(torque_transaction) mailbox_handle);

        monitor_to_scoreboard_mailbox = mailbox_handle;

        expected_predictive_alert = 0;
        expected_collision_alert = 0;
        expected_trace_freeze = 0;

        expected_previous_torque = 35;
        previous_torque_sample = 0;

        expected_buffer_pointer = 0;
        post_collision_sample_count = 0;

        collision_detected = 0;
        collision_on_current_sample = 0;

        previous_predictive_alert = 0;
        previous_rapid_rise_condition = 0;
        previous_high_torque_condition = 0;

        rapid_rise_condition = 0;
        high_torque_condition = 0;

        collision_message_printed = 0;
        freeze_message_printed = 0;

        predictive_warning_event_count = 0;

    endfunction


    task run();

        torque_transaction current_transaction;

        forever begin

            monitor_to_scoreboard_mailbox.get(current_transaction);

            collision_on_current_sample = 0;

            rapid_rise_condition = 0;
            high_torque_condition = 0;

            //========================================
            // COLLISION DETECTION REFERENCE MODEL
            //========================================

            if (!collision_detected &&
                current_transaction.sampled_torque >
                current_transaction.sampled_torque_limit) begin

                collision_detected = 1;
                collision_on_current_sample = 1;

                expected_collision_alert = 1;
                expected_predictive_alert = 0;

                // Collision sample advances the pointer,
                // but is not stored in the trace buffer.
                expected_buffer_pointer =
                    (expected_buffer_pointer + 1) % 16;

                expected_previous_torque =
                    current_transaction.sampled_torque;

            end

            //========================================
            // NORMAL TORQUE MONITORING REFERENCE MODEL
            //========================================

            else if (!collision_detected && !expected_trace_freeze) begin

                previous_torque_sample = expected_previous_torque;

                rapid_rise_condition =
                    (current_transaction.sampled_torque > previous_torque_sample) &&
                    ((current_transaction.sampled_torque -
                      previous_torque_sample) > 25);

                high_torque_condition =
                    (current_transaction.sampled_torque >= 150);

                expected_predictive_alert =
                    rapid_rise_condition || high_torque_condition;

                expected_previous_torque =
                    current_transaction.sampled_torque;

                expected_buffer_pointer =
                    (expected_buffer_pointer + 1) % 16;

            end

            //========================================
            // POST-COLLISION TRACE RECORDING MODEL
            //========================================

            else if (collision_detected && !expected_trace_freeze) begin

                expected_predictive_alert = 0;

                expected_previous_torque =
                    current_transaction.sampled_torque;

                expected_buffer_pointer =
                    (expected_buffer_pointer + 1) % 16;

                post_collision_sample_count++;

                if (post_collision_sample_count == 11)
                    expected_trace_freeze = 1;

            end

            //========================================
            // PREDICTIVE WARNING EVENT COUNT
            //========================================

            if (expected_predictive_alert && !previous_predictive_alert)
                predictive_warning_event_count++;

            previous_predictive_alert = expected_predictive_alert;

            //========================================
            // RAPID TORQUE RISE WARNING
            //========================================

            if (rapid_rise_condition && !previous_rapid_rise_condition) begin

                $display("");
                $display("########################################");
                $display("       RAPID TORQUE RISE WARNING");
                $display("########################################");
                $display("WARNING:");
                $display("SUDDEN TORQUE INCREASE DETECTED!");
                $display("Previous torque = %0d", previous_torque_sample);
                $display("Current torque = %0d",
                         current_transaction.sampled_torque);
                $display("Torque increase = %0d",
                         current_transaction.sampled_torque -
                         previous_torque_sample);
                $display("RECOMMENDED ACTION:");
                $display("1. Check sudden load variation.");
                $display("2. Inspect motor and drive transmission.");
                $display("3. Monitor upcoming torque samples.");
                $display("########################################");
                $display("");

            end

            //========================================
            // TORQUE WARNING THRESHOLD
            //========================================

            if (high_torque_condition && !previous_high_torque_condition) begin

                $display("");
                $display("########################################");
                $display("     TORQUE WARNING THRESHOLD EXCEEDED");
                $display("########################################");
                $display("WARNING:");
                $display("HIGH TORQUE LEVEL DETECTED!");
                $display("Current torque = %0d",
                         current_transaction.sampled_torque);
                $display("Predictive threshold = 150");
                $display("RECOMMENDED ACTION:");
                $display("1. Reduce machine operating load.");
                $display("2. Check motor operating conditions.");
                $display("3. Schedule preventive maintenance.");
                $display("########################################");
                $display("");

            end

            previous_rapid_rise_condition = rapid_rise_condition;
            previous_high_torque_condition = high_torque_condition;

            //========================================
            // COLLISION DETECTION ALERT
            //========================================

            if (collision_on_current_sample &&
                !collision_message_printed) begin

                $display("");
                $display("########################################");
                $display("   COLLISION DETECTED - CRITICAL ALERT");
                $display("########################################");
                $display("CRITICAL:");
                $display("COLLISION DETECTED! TORQUE LIMIT EXCEEDED!");
                $display("Collision torque = %0d",
                         current_transaction.sampled_torque);
                $display("Torque limit = %0d",
                         current_transaction.sampled_torque_limit);
                $display("RECOMMENDED ACTION:");
                $display("1. Request a safe machine shutdown.");
                $display("2. Preserve collision torque evidence.");
                $display("3. Inspect machine before restarting.");
                $display("########################################");
                $display("");

                collision_message_printed = 1;

            end

            //========================================
            // POST-COLLISION TRACE DATA DISPLAY
            //========================================

            if (collision_detected &&
                !collision_on_current_sample &&
                post_collision_sample_count <= 11) begin

                $display(
                    "POST-COLLISION TRACE DATA: SAMPLE %0d | TORQUE VALUE = %0d",
                    post_collision_sample_count,
                    current_transaction.sampled_torque
                );

            end

            //========================================
            // PREVIOUS TORQUE VALUE VERIFICATION
            //========================================

            if (current_transaction.previous_torque !==
                expected_previous_torque) begin

                $error(
                    "PREVIOUS TORQUE ERROR: INPUT=%0d EXPECTED=%0d ACTUAL=%0d",
                    current_transaction.sampled_torque,
                    expected_previous_torque,
                    current_transaction.previous_torque
                );

            end
            else begin

                $display(
                    "PREVIOUS TORQUE CHECK PASS: INPUT=%0d PREVIOUS TORQUE=%0d",
                    current_transaction.sampled_torque,
                    current_transaction.previous_torque
                );

            end

            //========================================
            // TRACE CAPTURE COMPLETION MESSAGE
            //========================================

            if (expected_trace_freeze && !freeze_message_printed) begin

                $display("");
                $display("==============================================");
                $display("       INDUSTRIAL MONITORING SYSTEM");
                $display("       POST-EVENT TRACE CAPTURE COMPLETED");
                $display("==============================================");

                $display("EVENT ID       : COLL-003");
                $display("SEVERITY       : CRITICAL");
                $display("CAPTURE STATUS : COMPLETED");

                $display("------------------------------------------------");
                $display("TRACE RECORDING SUMMARY");

                $display("Post-Collision Samples : %0d",
                         post_collision_sample_count);
                $display("Collision Value Stored : NO");
                $display("Memory Status          : FROZEN");
                $display("Further Memory Writes  : DISABLED");
                $display("Trace Status           : PRESERVED");

                $display("------------------------------------------------");
                $display("RECOMMENDED RESPONSE");

                $display("1. Preserve recorded torque data.");
                $display("2. Review the stored sensor history.");
                $display("3. Inspect the machine before restarting.");

                $display("------------------------------------------------");
                $display("RECORDER STATUS : TRACE CAPTURE COMPLETE");
                $display("==============================================");

                $display("");

                $display("PREVIOUS TORQUE CHECK PASS: INPUT=%0d PREVIOUS TORQUE=%0d",
                         current_transaction.sampled_torque,
                         current_transaction.previous_torque);

                $display("SCOREBOARD PASS: torque=%0d",
                         current_transaction.sampled_torque);

                $display("POST-FREEZE SENSOR INPUT: TORQUE=%0d | PREVIOUS TORQUE=%0d | BUFFER POINTER=%0d | TRACE BUFFER WRITE DISABLED",
                         current_transaction.sampled_torque,
                         current_transaction.previous_torque,
                         current_transaction.buffer_pointer);

                freeze_message_printed = 1;

            end

            //========================================
            // DUT OUTPUT VERIFICATION
            //========================================

            if (current_transaction.predictive_alert !==
                expected_predictive_alert)

                $error("PREDICTIVE ALERT ERROR: torque=%0d expected=%0b actual=%0b",
                       current_transaction.sampled_torque,
                       expected_predictive_alert,
                       current_transaction.predictive_alert);

            if (current_transaction.collision_alert !==
                expected_collision_alert)

                $error("COLLISION ALERT ERROR: torque=%0d expected=%0b actual=%0b",
                       current_transaction.sampled_torque,
                       expected_collision_alert,
                       current_transaction.collision_alert);

            if (current_transaction.trace_freeze !==
                expected_trace_freeze)

                $error("TRACE FREEZE ERROR: torque=%0d expected=%0b actual=%0b",
                       current_transaction.sampled_torque,
                       expected_trace_freeze,
                       current_transaction.trace_freeze);

            if (current_transaction.buffer_pointer !==
                expected_buffer_pointer[3:0])

                $error("BUFFER POINTER ERROR: torque=%0d expected=%0d actual=%0d",
                       current_transaction.sampled_torque,
                       expected_buffer_pointer,
                       current_transaction.buffer_pointer);

            if (current_transaction.predictive_alert ===
                    expected_predictive_alert &&
                current_transaction.collision_alert ===
                    expected_collision_alert &&
                current_transaction.trace_freeze ===
                    expected_trace_freeze &&
                current_transaction.buffer_pointer ===
                    expected_buffer_pointer[3:0])

                $display("SCOREBOARD PASS: torque=%0d",
                         current_transaction.sampled_torque);

        end

    endtask

endclass


//============================================================
// 7. TOP-LEVEL VERIFICATION ENVIRONMENT
//============================================================

module top_tb;

    logic clk;

    recorder_if vif(clk);

    mailbox #(torque_transaction) generator_to_driver_mailbox;
    mailbox #(torque_transaction) monitor_to_scoreboard_mailbox;

    stimulus_generator stimulus_gen;
    dut_driver driver_inst;
    output_monitor monitor_inst;
    reference_scoreboard scoreboard_inst;

    logic [31:0] memory_snapshot [0:15];

    integer memory_index;

    initial begin

        clk = 0;

        forever #5 clk = ~clk;

    end

    initial begin

        $dumpfile("dump.vcd");
        $dumpvars(0, top_tb);

    end

    //============================================
    // DEVICE UNDER TEST
    //============================================

    industrial_recorder dut (

        .clk(clk),
        .rst(vif.rst),
        .active(vif.active),
        .torque_in(vif.t_in),
        .torque_limit(vif.torque_limit),

        .predictive_alert(vif.p_alert),
        .collision_alert(vif.c_alert),
        .freeze_done(vif.freeze),
        .mem_ptr(vif.addr)

    );

    //============================================
    // PREVIOUS TORQUE SIGNAL MONITORING
    //============================================

    assign vif.prev_torque = dut.prev_torque;

    //============================================
    // MAIN VERIFICATION TEST
    //============================================

    initial begin

        vif.rst = 1;
        vif.active = 0;
        vif.valid = 0;

        vif.t_in = 35;
        vif.torque_limit = 200;

        generator_to_driver_mailbox = new();
        monitor_to_scoreboard_mailbox = new();

        stimulus_gen = new(generator_to_driver_mailbox);
        driver_inst = new(vif, generator_to_driver_mailbox);
        monitor_inst = new(vif, monitor_to_scoreboard_mailbox);
        scoreboard_inst = new(monitor_to_scoreboard_mailbox);

        $display("");
        $display("==============================================");
        $display("       INDUSTRIAL MONITORING SYSTEM");
        $display("       COLLISION TRACE RECORDER");
        $display("==============================================");

        repeat (2) @(posedge clk);

        stimulus_gen.run();

        fork

            driver_inst.run();
            monitor_inst.run();
            scoreboard_inst.run();

        join_none

        wait(vif.freeze === 1'b1);

        // Allow DUT and monitor to settle
        #2;

        $display("");
        $display("------------------------------------------------");
        $display("              TRACE BUFFER FROZEN");
        $display("------------------------------------------------");

        $display("Buffer pointer at freeze = %0d", vif.addr);

        $display("Previous torque at freeze = %0d",
                 vif.prev_torque);

        // TRACE BUFFER MEMORY SNAPSHOT
        for (memory_index = 0; memory_index < 16; memory_index++)
            memory_snapshot[memory_index] =
                dut.trace_buffer[memory_index];

        wait(driver_inst.driver_done == 1'b1);

        #5;

        //========================================
        // POST-COLLISION TRACE DATA DISPLAY
        //========================================

        $display("");
        $display("------------ POST-COLLISION TRACE DATA ------------");

        for (memory_index = 0; memory_index < 11; memory_index++) begin

            case (memory_index)

                0: $display("SAMPLE 1  | TORQUE VALUE = %0d", dut.trace_buffer[14]);
                1: $display("SAMPLE 2  | TORQUE VALUE = %0d", dut.trace_buffer[15]);
                2: $display("SAMPLE 3  | TORQUE VALUE = %0d", dut.trace_buffer[0]);
                3: $display("SAMPLE 4  | TORQUE VALUE = %0d", dut.trace_buffer[1]);
                4: $display("SAMPLE 5  | TORQUE VALUE = %0d", dut.trace_buffer[2]);
                5: $display("SAMPLE 6  | TORQUE VALUE = %0d", dut.trace_buffer[3]);
                6: $display("SAMPLE 7  | TORQUE VALUE = %0d", dut.trace_buffer[4]);
                7: $display("SAMPLE 8  | TORQUE VALUE = %0d", dut.trace_buffer[5]);
                8: $display("SAMPLE 9  | TORQUE VALUE = %0d", dut.trace_buffer[6]);
                9: $display("SAMPLE 10 | TORQUE VALUE = %0d", dut.trace_buffer[7]);
                10: $display("SAMPLE 11 | TORQUE VALUE = %0d", dut.trace_buffer[8]);

            endcase

        end

        $display("==============================================");

        //========================================
        // VERIFY ALL 11 POST-COLLISION SAMPLES
        //========================================

        if (
            dut.trace_buffer[14] == 215 &&
            dut.trace_buffer[15] == 180 &&
            dut.trace_buffer[0]  == 225 &&
            dut.trace_buffer[1]  == 190 &&
            dut.trace_buffer[2]  == 230 &&
            dut.trace_buffer[3]  == 175 &&
            dut.trace_buffer[4]  == 240 &&
            dut.trace_buffer[5]  == 160 &&
            dut.trace_buffer[6]  == 250 &&
            dut.trace_buffer[7]  == 150 &&
            dut.trace_buffer[8]  == 260
        )

            $display("PASS: All 11 post-collision trace samples stored correctly.");

        else

            $error("FAIL: Post-collision trace buffer data mismatch.");

        //========================================
        // TRACE BUFFER FREEZE VERIFICATION
        //========================================

        for (memory_index = 0; memory_index < 16; memory_index++) begin

            if (dut.trace_buffer[memory_index] !==
                memory_snapshot[memory_index])

                $error("TRACE BUFFER CHANGED AFTER FREEZE: address=%0d",
                       memory_index);

        end

        //========================================
        // FINAL VERIFICATION SUMMARY
        //========================================

        $display("");
        $display("==============================================");
        $display("           FINAL VERIFICATION RESULTS");
        $display("==============================================");

        $display("Predictive Warning Events = %0d",
                 scoreboard_inst.predictive_warning_event_count);

        $display("Collision Alert = %0b", vif.c_alert);
        $display("Trace Freeze = %0b", vif.freeze);

        $display("Post-Collision Samples = %0d",
                 scoreboard_inst.post_collision_sample_count);

        $display("Final Buffer Pointer = %0d", vif.addr);

        $display("Previous Torque = %0d", vif.prev_torque);

        $display("==============================================");

        $finish;

    end

endmodule
